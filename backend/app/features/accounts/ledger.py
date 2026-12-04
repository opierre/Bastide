"""Booking rows onto an account: the write side of the balance rule `balance` reads.

`balance` answers what an account held at any date from the cache, the monthly snapshots and
the opening balance. Each of those must move when rows land on the ledger, and in a set order
— a snapshot written before the rows behind it are counted, or a declared balance checked
against snapshots not yet shifted, corrupts balances without any error. `Ledger.book` is the
one place that does it, so callers hand over rows and never touch the snapshots themselves.
"""

from collections.abc import Sequence
from dataclasses import dataclass
from datetime import date
from typing import Protocol

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.months import first_of_month, last_of_month, month_index
from app.features.accounts.balance import (
    apply_delta,
    balance_at,
    month_end_balances,
    shift_opening_balance,
)
from app.features.accounts.models import Account, AccountBalanceSnapshot
from app.features.imports.models import ImportBatch
from app.features.transactions.models import Transaction


class DeclaredBalance(Protocol):
    """Where a statement says the account stands: an amount, and the date it holds at."""

    @property
    def amount_minor(self) -> int: ...

    @property
    def as_of(self) -> date | None: ...


@dataclass(frozen=True)
class BalanceMismatch:
    """A declared balance minus the one the ledger implies at the same date."""

    amount_minor: int
    as_of: date


class Ledger:
    """Books rows onto an account, keeping its cache, snapshots and recorded mismatches true."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def book(
        self,
        account: Account,
        rows: Sequence[Transaction],
        declared_balance: DeclaredBalance | None,
        *,
        period_start: date,
        period_end: date,
    ) -> BalanceMismatch | None:
        """Add ``rows`` to ``account`` and bring every figure derived from its ledger in step.

        ``period_start`` and ``period_end`` bound the statement the rows come from (rows it
        held that were already booked included): each month it closes gets a snapshot, and
        ``period_end`` stands in for a declared balance's missing as-of date. The rows' own
        parents (an import batch) must already be in the session.

        On the account's first rows, the declared balance sets the opening balance; afterwards
        it is compared against the ledger instead, and the gap, if any, is returned for the
        caller to record. Nothing is committed.
        """
        had_history = self._has_rows(account)
        self._db.add_all(rows)
        self._db.flush()

        apply_delta(account, sum(row.amount_minor for row in rows))

        # Before the balance check, which reads point-in-time balances off these snapshots.
        if rows:
            self._shift_later_snapshots(account, rows)
            self._settle_earlier_mismatches(account, rows)

        # Before any snapshot is written, so they are taken from the corrected base.
        mismatch = None
        if declared_balance is not None:
            as_of = declared_balance.as_of or period_end
            if had_history:
                mismatch = self._mismatch(account, declared_balance.amount_minor, as_of)
            else:
                self._reconcile_opening_balance(account, declared_balance.amount_minor, as_of)

        if rows:
            self._sync_month_boundary_snapshots(account, period_start, period_end)
        return mismatch

    def _has_rows(self, account: Account) -> bool:
        """Whether the account already has a ledger — i.e. these rows aren't its first."""
        return (
            self._db.scalar(
                select(Transaction.id).where(Transaction.account_id == account.id).limit(1)
            )
            is not None
        )

    def _shift_later_snapshots(self, account: Account, rows: Sequence[Transaction]) -> None:
        """Add the new rows to every snapshot already taken after them.

        A snapshot is cumulative — the whole balance at its month end — so rows booked on or
        before that date belong in it, even when they arrive after it was written. That is
        the case when a statement fills a gap behind later imports: without this, every
        balance read from a later snapshot (and the net-worth history) would still be missing
        the gap's rows.
        """
        earliest = min(row.booked_date for row in rows)
        snapshots = self._db.scalars(
            select(AccountBalanceSnapshot).where(
                AccountBalanceSnapshot.account_id == account.id,
                AccountBalanceSnapshot.period_end >= earliest,
            )
        )
        for snapshot in snapshots:
            snapshot.balance_minor += sum(
                row.amount_minor for row in rows if row.booked_date <= snapshot.period_end
            )
        # The session doesn't autoflush, and the balance reads that follow query the table.
        self._db.flush()

    def _settle_earlier_mismatches(self, account: Account, rows: Sequence[Transaction]) -> None:
        """Take the new rows off the mismatches earlier imports recorded.

        A mismatch is the declared balance minus the ledger's at its as-of date, so each row
        that arrives on or before that date moves it by its own amount. Importing the missing
        statement brings it to zero, which clears it: left as it was, the history would
        still warn about a gap that has been filled.
        """
        earliest = min(row.booked_date for row in rows)
        batches = self._db.scalars(
            select(ImportBatch).where(
                ImportBatch.account_id == account.id,
                ImportBatch.balance_mismatch_minor.is_not(None),
                ImportBatch.balance_mismatch_as_of >= earliest,
            )
        )
        for batch in batches:
            as_of = batch.balance_mismatch_as_of
            mismatch = (batch.balance_mismatch_minor or 0) - sum(
                row.amount_minor for row in rows if as_of and row.booked_date <= as_of
            )
            if mismatch == 0:
                batch.balance_mismatch_minor = None
                batch.balance_mismatch_as_of = None
            else:
                batch.balance_mismatch_minor = mismatch

    def _reconcile_opening_balance(self, account: Account, declared: int, as_of: date) -> None:
        """Derive the account's opening balance from the balance a statement declares.

        `opening_balance_minor` is the seed the ledger is added to, so it means "what
        this account held before its first transaction" — a figure nobody can look up.
        Asked for it directly, a user reasonably types today's balance instead, and every
        transaction in the statement then gets counted twice. The statement already knows
        the answer, so we work backwards from it::

            opening = declared balance − (rows booked on or before its as-of date)

        which is the opening balance moved by the gap between the declared balance and the
        one the ledger implies at that date.

        **Only on an account's first rows**, deliberately. A later statement's balance
        is equally true, but re-deriving from it would silently absorb any gap in the
        ledger (months the user never imported) into the opening balance, moving the
        error rather than fixing it. Once there is history, `_mismatch` compares against it
        instead of overwriting it.
        """
        gap = declared - balance_at(self._db, account, as_of)
        shift_opening_balance(self._db, account, account.opening_balance_minor + gap)

    def _mismatch(self, account: Account, declared: int, as_of: date) -> BalanceMismatch | None:
        """Compare a declared balance against what the ledger implies at the same date.

        A non-zero gap means the bank and the ledger disagree — a missed statement, an
        un-imported gap, or a bad prior correction — and it is returned to be recorded rather
        than absorbed into the opening balance or the cache, so the user sees it and can decide
        how to fix it (e.g. patch `opening_balance_minor`, or track down the missing rows).
        """
        gap = declared - balance_at(self._db, account, as_of)
        return BalanceMismatch(amount_minor=gap, as_of=as_of) if gap != 0 else None

    def _sync_month_boundary_snapshots(
        self, account: Account, period_start: date, period_end: date
    ) -> None:
        """Write a monthly snapshot for each calendar month the statement closes.

        A month only "closes" once the statement runs past its end, so the in-progress final
        month (period_end's own month) is never snapshotted here. A month that already has a
        snapshot is left alone: `_shift_later_snapshots` has already added the new rows. The
        balances come from `month_end_balances`, so the query count does not grow with the
        number of months.
        """
        first, last = month_index(period_start), month_index(period_end) - 1
        if last < first:
            return
        held = set(
            self._db.scalars(
                select(AccountBalanceSnapshot.period_end).where(
                    AccountBalanceSnapshot.account_id == account.id,
                    AccountBalanceSnapshot.period_end >= first_of_month(first),
                    AccountBalanceSnapshot.period_end <= last_of_month(last),
                )
            )
        )
        balances = month_end_balances(self._db, [account], first, last)[account.id]
        for month, balance_minor in zip(range(first, last + 1), balances, strict=True):
            month_end = last_of_month(month)
            if month_end not in held:
                self._db.add(
                    AccountBalanceSnapshot(
                        account_id=account.id, period_end=month_end, balance_minor=balance_minor
                    )
                )
