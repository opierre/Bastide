"""Booking rows onto an account: the write side of the balance rule `balance` reads.

`balance` answers what an account held at any date from the cache, the monthly snapshots and
the opening balance. Each of those must move when rows land on the ledger, and in a set order
— a snapshot written before the rows behind it are counted, or a declared balance checked
against snapshots not yet shifted, corrupts balances without any error. `Ledger.book` is the
one place that does it, so callers hand over rows and never touch the snapshots themselves.
"""

from collections.abc import Sequence
from datetime import date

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


class Ledger:
    """Books rows onto an account, keeping its cache, snapshots and recorded mismatches true."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def book(self, account: Account, rows: Sequence[Transaction], batch: ImportBatch) -> None:
        """Add ``rows`` to ``account`` and bring every figure derived from its ledger in step.

        ``batch`` is the statement the rows come from, already in the session. Its period
        bounds the statement (rows it held that were already booked included): each month it
        closes gets a snapshot.

        On the account's first rows, the balance the batch declares sets the opening balance;
        afterwards it is only compared against the ledger. Nothing is committed.
        """
        had_history = self._has_rows(account)
        self._db.add_all(rows)
        self._db.flush()

        apply_delta(account, sum(row.amount_minor for row in rows))

        # Before the balance check, which reads point-in-time balances off these snapshots.
        if rows:
            self._shift_later_snapshots(account, rows)

        # Before any snapshot is written, so they are taken from the corrected base.
        declared, as_of = batch.declared_balance_minor, batch.declared_balance_as_of
        if not had_history and declared is not None and as_of is not None:
            self._reconcile_opening_balance(account, declared, as_of)

        if rows:
            self._sync_month_boundary_snapshots(account, batch.period_start, batch.period_end)
        self._refresh_mismatches(account)

    def set_opening_balance(self, account: Account, opening_balance_minor: int) -> None:
        """Correct the account's opening balance by hand, with every figure derived from it."""
        shift_opening_balance(self._db, account, opening_balance_minor)
        self._refresh_mismatches(account)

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

    def _refresh_mismatches(self, account: Account) -> None:
        """Compare every balance the account's statements declared with the ledger as it is now.

        A non-zero gap means the bank and the ledger disagree — a missed statement or a bad
        correction — and it is recorded rather than absorbed into the opening balance or the
        cache, so the user sees it and can decide how to fix it. Recomputed from the declared
        balance each time, so a gap that is filled clears and one that opens later shows.
        """
        self._db.flush()
        batches = self._db.scalars(
            select(ImportBatch).where(
                ImportBatch.account_id == account.id,
                ImportBatch.declared_balance_minor.is_not(None),
            )
        )
        for batch in batches:
            declared, as_of = batch.declared_balance_minor, batch.declared_balance_as_of
            if declared is None or as_of is None:
                continue
            # shortcut: two queries per statement, batch the reads if an account holds hundreds
            gap = declared - balance_at(self._db, account, as_of)
            batch.balance_mismatch_minor = gap or None
            batch.balance_mismatch_as_of = as_of if gap else None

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
        error rather than fixing it. Once there is history, `_refresh_mismatches` compares
        against it instead of overwriting it.
        """
        gap = declared - balance_at(self._db, account, as_of)
        shift_opening_balance(self._db, account, account.opening_balance_minor + gap)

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
