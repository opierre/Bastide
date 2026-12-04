"""Business logic for OFX/QFX import: parse, normalize, dedup, persist atomically."""

import hashlib
from collections.abc import Callable
from datetime import date
from typing import Protocol
from uuid import uuid4

from sqlalchemy.orm import Session

from app.core.errors import NotFoundError, ValidationError
from app.features.accounts.ledger import Ledger
from app.features.accounts.models import Account
from app.features.accounts.service import AccountService
from app.features.auth.models import User
from app.features.imports.canonical import CanonicalTransaction, normalize
from app.features.imports.models import ImportBatch
from app.features.imports.parsers.ofx import (
    OfxParseError,
    Statement,
    parse_statements,
)
from app.features.imports.repository import ImportRepository
from app.features.rules.engine import match_rule, prepare
from app.features.rules.repository import RuleRepository
from app.features.transactions.models import Transaction

_QFX_EXTENSION = ".qfx"


class RunEnqueuer(Protocol):
    """Starts stage-2 categorisation over what an import left for review.

    A protocol rather than a direct call into the categorisation feature: the import pipeline
    has no business knowing a model exists, and stating the dependency this narrowly is what
    lets an import with no enqueuer wired behave as a rules-only import.

    Implementations must be silent — an import that has already committed cannot be failed by
    anything that happens after it.
    """

    def __call__(self, user: User, account_id: str, import_batch_id: str) -> None: ...


class ImportBatchNotFoundError(NotFoundError):
    """Raised when an import batch doesn't exist or doesn't belong to the caller."""

    code = "IMPORT_BATCH_NOT_FOUND"


class ImportStatementRequiredError(ValidationError):
    """Raised when a file holds several statements and the caller named none of them."""

    code = "IMPORT_STATEMENT_REQUIRED"


class ImportStatementNotFoundError(ValidationError):
    """Raised when the file holds no statement for the account number the caller named."""

    code = "IMPORT_STATEMENT_NOT_FOUND"


def _select_statement(statements: list[Statement], account_number: str | None) -> Statement:
    """The statement to import: the one named, else the file's only one.

    Raises:
        ImportStatementRequiredError: several statements and none named.
        ImportStatementNotFoundError: none matches ``account_number``.
    """
    if account_number is None:
        if len(statements) > 1:
            raise ImportStatementRequiredError(
                "This file holds several statements; name the one to import.",
                details={"statements": [s.account_number for s in statements]},
            )
        return statements[0]
    for statement in statements:
        if statement.account_number == account_number.strip():
            return statement
    raise ImportStatementNotFoundError(
        "This file holds no statement for that account.",
        details={"statement": account_number},
    )


class ImportService:
    """Parses an uploaded OFX/QFX file into the ledger, atomically, once per unique file."""

    def __init__(
        self,
        repository: ImportRepository,
        account_service: AccountService,
        db: Session,
        clock: Callable[[], date] = date.today,
        run_enqueuer: RunEnqueuer | None = None,
    ) -> None:
        self._repository = repository
        self._account_service = account_service
        self._db = db
        self._ledger = Ledger(db)
        self._clock = clock
        # Absent means stage 2 is simply not wired here: the import behaves as it did before
        # the model existed, which is also what every test constructing this service without
        # one gets.
        self._run_enqueuer = run_enqueuer

    def list_for_user(self, user_id: str) -> list[ImportBatch]:
        """List a user's import batches, most recent first (the import history)."""
        return self._repository.list_by_user(user_id)

    def get(self, user_id: str, batch_id: str) -> ImportBatch:
        """Fetch a single import batch the user owns.

        Raises:
            ImportBatchNotFoundError: no such batch, or it belongs to another user.
        """
        batch = self._repository.get_by_id_for_user(batch_id, user_id)
        if batch is None:
            raise ImportBatchNotFoundError("Import batch not found.")
        return batch

    def import_file(
        self,
        user: User,
        account_id: str,
        file_name: str,
        content: bytes,
        statement: str | None = None,
    ) -> ImportBatch:
        """Import one statement of an OFX/QFX file into ``account_id``, scoped to ``user``.

        ``statement`` is the `ACCTID` of the statement to import. It may be left out when the
        file holds a single statement; a file covering several accounts is imported one
        statement per call, each into its own account.

        Raises:
            AccountNotFoundError: no such account, or it belongs to another user.
            ImportStatementRequiredError: the file holds several statements and none was named.
            ImportStatementNotFoundError: the file holds no statement for ``statement``.
        """
        account = self._account_service.get(user.id, account_id)
        file_hash = hashlib.sha256(content).hexdigest()

        # Keyed by account, so each statement of a multi-account file gets its own batch.
        existing_batch = self._repository.find_batch_by_file_hash(account.id, file_hash)
        if existing_batch is not None:
            return existing_batch

        source_format = "qfx" if file_name.lower().endswith(_QFX_EXTENSION) else "ofx"

        try:
            statements = parse_statements(content)
        except OfxParseError as exc:
            return self._repository.save(
                self._failed_batch(user, account, source_format, file_name, file_hash, exc),
                transactions=[],
            )
        selected = _select_statement(statements, statement)

        # A statement declares where the account stands, not just how it moved — but the
        # tag is optional, so this stays None for an exporter that omits `LEDGERBAL`.
        declared_balance = selected.ledger_balance

        canonical_transactions = [
            normalize(raw, account_id=account.id, currency=account.currency)
            for raw in selected.transactions
        ]

        today = self._clock()
        period_start = min((t.booked_date for t in canonical_transactions), default=today)
        period_end = max((t.booked_date for t in canonical_transactions), default=today)

        new_rows, duplicate_count = self._dedup(account.id, canonical_transactions)
        rules = prepare(RuleRepository(self._db).list_enabled_by_user(user.id))

        batch = ImportBatch(
            id=str(uuid4()),
            user_id=user.id,
            account_id=account.id,
            source_format=source_format,
            file_name=file_name,
            file_hash=file_hash,
            period_start=period_start,
            period_end=period_end,
            transaction_count=len(canonical_transactions),
            new_count=len(new_rows),
            duplicate_count=duplicate_count,
            status="success",
        )

        new_transactions = []
        for row in new_rows:
            transaction = Transaction(
                account_id=account.id,
                import_batch_id=batch.id,
                booked_date=row.booked_date,
                value_date=row.value_date,
                amount_minor=row.amount_minor,
                currency=row.currency,
                description_raw=row.description_raw,
                description_clean=row.description_clean,
                memo=row.memo,
                merchant=row.merchant,
                category_id=None,
                categorization_source="uncategorized",
                needs_review=True,
                fitid=row.fitid,
                dedup_hash=row.dedup_hash,
            )
            matched_rule = match_rule(transaction, rules)
            if matched_rule is not None:
                transaction.category_id = matched_rule.category_id
                transaction.categorization_source = "rule"
                transaction.rule_id = matched_rule.id
                transaction.needs_review = False
            new_transactions.append(transaction)

        # The batch goes in first: the rows `book` adds reference it.
        self._db.add(batch)
        mismatch = self._ledger.book(
            account,
            new_transactions,
            declared_balance,
            period_start=period_start,
            period_end=period_end,
        )
        if mismatch is not None:
            batch.balance_mismatch_minor = mismatch.amount_minor
            batch.balance_mismatch_as_of = mismatch.as_of

        saved = self._repository.save(batch, new_transactions)

        # Only once the batch has committed, and only from the success path: a run over rows
        # that were never persisted would have nothing to categorise. The import does not wait
        # on the model — the enqueuer starts the run and returns.
        if self._run_enqueuer is not None:
            self._run_enqueuer(user, account.id, saved.id)

        return saved

    def _failed_batch(
        self,
        user: User,
        account: Account,
        source_format: str,
        file_name: str,
        file_hash: str,
        exc: Exception,
    ) -> ImportBatch:
        """Build a `failed` batch record for a file that couldn't be parsed at all."""
        return ImportBatch(
            id=str(uuid4()),
            user_id=user.id,
            account_id=account.id,
            source_format=source_format,
            file_name=file_name,
            file_hash=file_hash,
            period_start=self._clock(),
            period_end=self._clock(),
            transaction_count=0,
            new_count=0,
            duplicate_count=0,
            status="failed",
            error_message=str(exc),
        )

    def _dedup(
        self, account_id: str, canonical_transactions: list[CanonicalTransaction]
    ) -> tuple[list[CanonicalTransaction], int]:
        """Split canonical rows into new vs. duplicate, per the fitid-else-hash dedup rule.

        Checks both rows already booked on the account and repeats within this same file.
        """
        fitids = [t.fitid for t in canonical_transactions if t.fitid is not None]
        hashes = [t.dedup_hash for t in canonical_transactions if t.fitid is None]
        seen_fitids = self._repository.existing_fitids(account_id, fitids)
        seen_hashes = self._repository.existing_dedup_hashes(account_id, hashes)

        new_rows: list[CanonicalTransaction] = []
        duplicate_count = 0
        for row in canonical_transactions:
            if row.fitid is not None:
                is_duplicate = row.fitid in seen_fitids
                if not is_duplicate:
                    seen_fitids.add(row.fitid)
            else:
                is_duplicate = row.dedup_hash in seen_hashes
                if not is_duplicate:
                    seen_hashes.add(row.dedup_hash)

            if is_duplicate:
                duplicate_count += 1
            else:
                new_rows.append(row)

        return new_rows, duplicate_count
