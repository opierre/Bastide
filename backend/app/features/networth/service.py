"""Business logic for the net-worth synthesis.

One derived view, and one kind of stored money: the month-end totals a user declares for the
time before their first import. Assets are account balances, held property shares and
placements at their declared value;
liabilities are the outstanding principal of active loans. Goals and subscriptions take no part:
a goal labels money already inside an account, and a future charge is not a debt. The held
share and the schedule come from their own features — reused, not recomputed.
"""

from collections.abc import Sequence
from datetime import date

from app.core.errors import NotFoundError, ValidationError
from app.core.months import (
    first_of_month,
    last_of_month,
    month_index,
    month_key,
    parse_month,
)
from app.features.accounts.balance import current_balances
from app.features.accounts.models import Account
from app.features.auth.models import User
from app.features.mortgages.engine import Schedule
from app.features.mortgages.service import ACTIVE, schedule_for
from app.features.networth.models import DeclaredBalance
from app.features.networth.repository import NetWorthRepository
from app.features.networth.schemas import (
    CompositionEntry,
    CompositionGroup,
    DeclaredBalanceRead,
    NetWorthAssets,
    NetWorthLiabilities,
    NetWorthPoint,
    NetWorthSummary,
    PointSource,
)
from app.features.placements.engine import Holding
from app.features.properties.service import held_share_minor

_BPS_PER_UNIT = 10_000


class DeclaredMonthNotClosedError(ValidationError):
    """Raised when a total is declared for the current month or a later one.

    The series holds closed months only, and a month still running has no end-of-month figure
    yet: such a total could never be drawn, so it is refused rather than stored.
    """

    code = "DECLARED_MONTH_NOT_CLOSED"


class DeclaredBalanceNotFoundError(NotFoundError):
    """Raised when the caller has no declared total for that month."""

    code = "DECLARED_BALANCE_NOT_FOUND"


def shares_bps(amounts: Sequence[int]) -> list[int]:
    """Each amount's share of their sum in bps, summing to exactly 10000 by largest remainder.

    Amounts are signed (a credit account is negative), so a share can be too. With a sum that
    is not positive, a percentage of it means nothing and every share is 0.
    """
    total = sum(amounts)
    if total <= 0:
        return [0] * len(amounts)
    floors = [amount * _BPS_PER_UNIT // total for amount in amounts]
    remainders = [
        amount * _BPS_PER_UNIT - floor * total
        for amount, floor in zip(amounts, floors, strict=True)
    ]
    shortfall = _BPS_PER_UNIT - sum(floors)
    # Ties go to the earlier entry, so the result is deterministic for a given order.
    for position in sorted(range(len(amounts)), key=lambda i: -remainders[i])[:shortfall]:
        floors[position] += 1
    return floors


class NetWorthService:
    """Derives the net-worth summary for one user, per request."""

    def __init__(self, repository: NetWorthRepository) -> None:
        self._repository = repository

    def summary(self, user: User, today: date) -> NetWorthSummary:
        """The summary as of `today`, with the series over every closed month before it.

        The series is built from month-end figures only: the current month has no snapshot,
        so it is not in the series, and the month delta compares the last two closed months.
        """
        every_account = self._repository.accounts(user.id)
        accounts = [account for account in every_account if not account.archived]
        every_property = self._repository.properties(user.id)
        properties = [prop for prop in every_property if not prop.archived]
        every_loan = self._repository.mortgages(user.id)
        loans = [
            (loan.first_payment_date, loan.ended_on, schedule_for(loan)) for loan in every_loan
        ]
        schedules = [
            schedule
            for loan, (_, _, schedule) in zip(every_loan, loans, strict=True)
            if loan.status == ACTIVE
        ]

        balances = current_balances(accounts)
        accounts_minor = sum(balances.values())
        held = [
            (prop.kind, held_share_minor(prop.market_value_minor, prop.ownership_bps))
            for prop in properties
        ]
        holdings = [
            (
                prop.acquired_on,
                prop.archived_on,
                held_share_minor(prop.market_value_minor, prop.ownership_bps),
            )
            for prop in every_property
        ]
        properties_minor = sum(share for _, share in held)
        mortgages_minor = sum(schedule.outstanding_at(today) for schedule in schedules)
        investments = self._repository.investments(user.id)
        by_envelope: dict[str, int] = {}
        for investment in investments:
            if investment.is_held_on(today):
                by_envelope[investment.envelope] = by_envelope.get(
                    investment.envelope, 0
                ) + investment.value_on(today)
        investments_minor = sum(by_envelope.values())

        by_type: dict[str, int] = {}
        for account in accounts:
            by_type[account.type] = by_type.get(account.type, 0) + balances[account.id]
        by_kind: dict[str, int] = {}
        for kind, share in held:
            by_kind[kind] = by_kind.get(kind, 0) + share
        slices: list[tuple[CompositionGroup, str, int]] = [
            ("account", key, amount) for key, amount in by_type.items()
        ] + [("property", key, amount) for key, amount in by_kind.items()]
        slices += [("investment", key, amount) for key, amount in by_envelope.items()]
        composition = [
            CompositionEntry(group=group, key=key, amount_minor=amount, share_bps=share)
            for (group, key, amount), share in zip(
                slices, shares_bps([amount for _, _, amount in slices]), strict=True
            )
        ]

        series = self._series(user.id, every_account, holdings, loans, today, investments)
        previous = series[-2].net_worth_minor if len(series) >= 2 else None
        month_delta = None if previous is None else series[-1].net_worth_minor - previous
        return NetWorthSummary(
            assets=NetWorthAssets(
                accounts_minor=accounts_minor,
                properties_minor=properties_minor,
                investments_minor=investments_minor,
            ),
            liabilities=NetWorthLiabilities(mortgages_minor=mortgages_minor),
            net_worth_minor=accounts_minor + properties_minor + investments_minor - mortgages_minor,
            composition=composition,
            month_delta_minor=month_delta,
            month_delta_pct=(
                month_delta / previous * 100
                if month_delta is not None and previous is not None and previous > 0
                else None
            ),
            series=series,
            property_values_held_flat=bool(properties),
            valued_on_oldest=min((prop.valued_on for prop in properties), default=None),
            currency=user.currency,
        )

    def _series(
        self,
        user_id: str,
        accounts: Sequence[Account],
        holdings: Sequence[tuple[date | None, date | None, int]],
        loans: Sequence[tuple[date, date | None, Schedule]],
        today: date,
        investments: Sequence[Holding],
    ) -> list[NetWorthPoint]:
        """Net worth at each closed month end that has a snapshot or a declared total.

        The series runs from the oldest such month to last month; the panel picks the range it
        shows. A month with neither is omitted rather than zeroed: a zero net worth because
        nothing was imported yet is a false statement. In a month with a snapshot, every account
        counts at its month-end balance from the accounts' balance module — the series the
        account detail curve draws — even an account with no snapshot of its own that month.
        A month without one takes the user's declared total in place of the accounts: the
        ledger, when it has the month, always wins, and the two are never added up.
        Property values are held flat at their one declared value; loans follow their schedule.

        An archived account or property, or a repaid or archived loan, counts for the months
        that ended before the day it left, so leaving never rewrites the past.

        `holdings` are `(acquired_on, archived_on, held share)` and `loans` are `(first payment
        date, ended_on, schedule)`. Neither counts before it existed: a property enters at its
        acquisition month, a loan the month before its first payment — when it is paid out, the
        date the app does not record. Counting both all along would add the down payment twice
        before the purchase: once as the cash still in the accounts, once inside property − loan.
        A property without an acquisition date counts all along, as there is no date to start at.
        A placement counts from its opening to its closing, at its last declared value on or
        before the month end, or its net payments before its first declaration.
        """
        current = month_index(today)
        window_end = first_of_month(current)
        snapshot_months = {
            month_index(period_end)
            for period_end in self._repository.snapshot_month_ends(user_id)
            if period_end < window_end
        }
        declared = {
            month_index(row.period_end): row.amount_minor
            for row in self._repository.declared(user_id, window_end)
        }
        data_months = snapshot_months | declared.keys()
        if not data_months:
            return []
        first = min(data_months)
        balances = self._repository.month_end_balances(accounts, first, current - 1)

        archived_on = {account.id: account.archived_on for account in accounts}

        points: list[NetWorthPoint] = []
        for month in range(first, current):
            month_end = last_of_month(month)
            source: PointSource
            if month in snapshot_months:
                source = "ledger"
                accounts_minor = sum(
                    series[month - first]
                    for account_id, series in balances.items()
                    if _counts_at(archived_on[account_id], month_end)
                )
            elif month in declared:
                source = "declared"
                accounts_minor = declared[month]
            else:
                continue
            properties_minor = sum(
                share
                for acquired_on, left_on, share in holdings
                if (acquired_on is None or acquired_on <= month_end)
                and _counts_at(left_on, month_end)
            )
            mortgages_minor = sum(
                schedule.outstanding_at(month_end)
                for first_payment, ended_on, schedule in loans
                if month >= month_index(first_payment) - 1 and _counts_at(ended_on, month_end)
            )
            investments_minor = sum(investment.value_on(month_end) for investment in investments)
            points.append(
                NetWorthPoint(
                    month=month_key(month),
                    net_worth_minor=(
                        accounts_minor + properties_minor + investments_minor - mortgages_minor
                    ),
                    source=source,
                )
            )
        return points

    def declared(self, user: User) -> list[DeclaredBalanceRead]:
        """The user's declared totals, oldest first, each flagged when the ledger covers it."""
        ledger = self._repository.snapshot_month_ends(user.id)
        return [
            _declared_read(row, row.period_end in ledger)
            for row in self._repository.declared(user.id)
        ]

    def declare(
        self, user: User, month: str, amount_minor: int, today: date
    ) -> DeclaredBalanceRead:
        """Record, or replace, the total all accounts held at the end of `month`.

        Raises:
            DeclaredMonthNotClosedError: `month` is the current month or a later one.
        """
        index = parse_month(month)
        if index >= month_index(today):
            raise DeclaredMonthNotClosedError(
                "A balance can only be declared for a month that has ended.",
                details={"month": month},
            )
        period_end = last_of_month(index)
        row = self._repository.declared_at(user.id, period_end) or DeclaredBalance(
            user_id=user.id, period_end=period_end
        )
        row.amount_minor = amount_minor
        row.currency = user.currency
        row = self._repository.save_declared(row)
        return _declared_read(row, period_end in self._repository.snapshot_month_ends(user.id))

    def remove_declared(self, user: User, month: str) -> None:
        """Delete the user's declared total for `month`.

        Raises:
            DeclaredBalanceNotFoundError: there is none for that month.
        """
        row = self._repository.declared_at(user.id, last_of_month(parse_month(month)))
        if row is None:
            raise DeclaredBalanceNotFoundError(
                "No balance is declared for that month.", details={"month": month}
            )
        self._repository.delete_declared(row)


def _counts_at(left_on: date | None, month_end: date) -> bool:
    """Whether an item archived, repaid or ended on `left_on` (None: never) counts then."""
    return left_on is None or month_end < left_on


def _declared_read(row: DeclaredBalance, superseded: bool) -> DeclaredBalanceRead:
    return DeclaredBalanceRead(
        month=month_key(month_index(row.period_end)),
        amount_minor=row.amount_minor,
        currency=row.currency,
        superseded=superseded,
    )
