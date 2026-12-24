"""Data access for the net-worth summary and the declared month-end totals.

Every other query here reads another feature's rows — accounts, imports, the ledger,
properties, loans — the way the dashboard reads the ledger: aggregates over them,
never a write. Placements are read through their own feature's repository.
One query per table for the whole summary, so the cost does not grow with the number of accounts
or loans. The declared totals are this feature's own table, and the only one it writes.
"""

from collections.abc import Sequence
from datetime import date

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.months import last_of_month, month_index
from app.features.accounts.balance import month_end_balances
from app.features.accounts.models import Account
from app.features.imports.models import ImportBatch
from app.features.mortgages.models import Mortgage
from app.features.networth.models import DeclaredBalance
from app.features.placements.engine import Holding
from app.features.placements.repository import PlacementRepository
from app.features.properties.models import Property

#: Deferred cards never count (see `accounts`); archived accounts still count in the past.
_COUNTED_TYPE = Account.type != "deferred_card"


class NetWorthRepository:
    """The rows net worth is derived from, always scoped to a user."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def accounts(self, user_id: str) -> list[Account]:
        """The user's accounts that net worth counts now or did in the past, oldest first.

        Deferred cards are left out: what a card owes is at most one cycle, and the account it
        is paid from settles it: counted too, a month's card spending would leave net worth
        twice — once when bought, once when the debit lands. Archived accounts are included for
        the months before `archived_on`; the caller drops them from the current figures.
        """
        return list(
            self._db.scalars(
                select(Account)
                .where(Account.user_id == user_id, _COUNTED_TYPE)
                .order_by(Account.created_at)
            )
        )

    def properties(self, user_id: str) -> list[Property]:
        """Every property of the user's, archived ones included for the series, oldest first."""
        return list(
            self._db.scalars(
                select(Property).where(Property.user_id == user_id).order_by(Property.created_at)
            )
        )

    def investments(self, user_id: str) -> list[Holding]:
        """Every placement of the user's with its dated history, oldest first.

        Read through the placements feature's repository, the one place its tables are queried.
        Closed ones are included: they counted until their closing date, which the series needs.
        """
        return PlacementRepository(self._db).holdings(user_id)

    def mortgages(self, user_id: str) -> list[Mortgage]:
        """Every loan of the user's, repaid and archived ones included for the series."""
        return list(
            self._db.scalars(
                select(Mortgage).where(Mortgage.user_id == user_id).order_by(Mortgage.created_at)
            )
        )

    def month_end_balances(
        self, accounts: Sequence[Account], first_month: int, last_month: int
    ) -> dict[str, list[int]]:
        """Each account's month-end balances over the months given, from the accounts feature.

        The same rule and the same series the account detail curve draws: see
        `app.features.accounts.balance.month_end_balances`.
        """
        return month_end_balances(self._db, accounts, first_month, last_month)

    def statement_months(self, user_id: str) -> set[int]:
        """Every month, as `app.core.months` indexes, that an imported statement covers.

        Only for the accounts net worth counts: deferred cards are left out as the summary
        leaves them out, and so are an archived account's months from its archive date on.
        """
        periods = self._db.execute(
            select(ImportBatch.period_start, ImportBatch.period_end, Account.archived_on)
            .join(Account, Account.id == ImportBatch.account_id)
            .where(Account.user_id == user_id, _COUNTED_TYPE, ImportBatch.status != "failed")
        ).tuples()
        return {
            month
            for start, end, archived_on in periods
            for month in range(month_index(start), month_index(end) + 1)
            if archived_on is None or last_of_month(month) < archived_on
        }

    def declared(self, user_id: str, before: date | None = None) -> list[DeclaredBalance]:
        """The user's declared totals, oldest first; only those dated before `before` if given."""
        query = select(DeclaredBalance).where(DeclaredBalance.user_id == user_id)
        if before is not None:
            query = query.where(DeclaredBalance.period_end < before)
        return list(self._db.scalars(query.order_by(DeclaredBalance.period_end)))

    def declared_at(self, user_id: str, period_end: date) -> DeclaredBalance | None:
        """The user's declared total for one month end, or `None`."""
        return self._db.scalar(
            select(DeclaredBalance).where(
                DeclaredBalance.user_id == user_id, DeclaredBalance.period_end == period_end
            )
        )

    def save_declared(self, row: DeclaredBalance) -> DeclaredBalance:
        """Insert or update one declared total."""
        self._db.add(row)
        self._db.commit()
        self._db.refresh(row)
        return row

    def delete_declared(self, row: DeclaredBalance) -> None:
        self._db.delete(row)
        self._db.commit()
