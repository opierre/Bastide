"""Booking rows onto an account: the write side of the balance rule `balance` reads.

Every statement stands on its own: it adds its rows, and the balance it declares is taken as
true at its date. Nothing is inferred about the time between two statements, so the order they
are imported in never matters.
"""

from collections.abc import Sequence
from datetime import date

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.features.accounts.balance import balance_at
from app.features.accounts.models import Account, AccountBalanceSnapshot
from app.features.transactions.models import Transaction


class Ledger:
    """Books rows onto an account, keeping its opening and current balances true."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def book(
        self,
        account: Account,
        rows: Sequence[Transaction],
        declared_minor: int | None,
        as_of: date,
    ) -> None:
        """Add one statement's ``rows``, and the balance it declares at ``as_of`` if any.

        The rows' own parents (an import batch) must already be in the session. Nothing is
        committed.
        """
        self._db.add_all(rows)
        if declared_minor is not None:
            self._declare(account, declared_minor, as_of)
        # The session doesn't autoflush, and the balance reads that follow query the tables.
        self._db.flush()
        self._derive_opening_balance(account)
        self._refresh_cache(account)

    def set_opening_balance(self, account: Account, opening_balance_minor: int) -> None:
        """Correct by hand the opening balance of an account no statement declared one for."""
        account.opening_balance_minor = opening_balance_minor
        self._refresh_cache(account)

    def _declare(self, account: Account, balance_minor: int, as_of: date) -> None:
        """Record a declared balance; the last statement imported wins on a date."""
        snapshot = self._db.scalar(
            select(AccountBalanceSnapshot).where(
                AccountBalanceSnapshot.account_id == account.id,
                AccountBalanceSnapshot.period_end == as_of,
            )
        )
        if snapshot is None:
            snapshot = AccountBalanceSnapshot(account_id=account.id, period_end=as_of)
            self._db.add(snapshot)
        snapshot.balance_minor = balance_minor

    def _derive_opening_balance(self, account: Account) -> None:
        """Work back from the first declared balance to what the account held before any row.

        A user asked for that figure reasonably types today's balance instead, so a declared
        one replaces it. An account with none keeps the typed figure.
        """
        first = self._db.scalar(
            select(AccountBalanceSnapshot)
            .where(AccountBalanceSnapshot.account_id == account.id)
            .order_by(AccountBalanceSnapshot.period_end)
            .limit(1)
        )
        if first is None:
            return
        moved = self._db.scalar(
            select(func.sum(Transaction.amount_minor)).where(
                Transaction.account_id == account.id, Transaction.booked_date <= first.period_end
            )
        )
        account.opening_balance_minor = first.balance_minor - int(moved or 0)

    def _refresh_cache(self, account: Account) -> None:
        account.cached_balance_minor = balance_at(self._db, account, date.max)
