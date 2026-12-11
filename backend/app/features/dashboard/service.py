"""Business logic for the dashboard: the month view and the category habits."""

from datetime import date

from app.core.errors import ValidationError
from app.core.money import divide_rounding_half_away
from app.core.months import first_of_month, month_index, month_key, parse_month
from app.features.categories.hues import CategoryHue
from app.features.dashboard.repository import DashboardRepository
from app.features.dashboard.schemas import (
    CategoryBreakdown,
    CategoryHabit,
    DashboardHabits,
    DashboardMonth,
    DashboardSavings,
    DashboardSummary,
    SavingsPoint,
)
from app.features.settings.models import DEFAULT_SAVINGS_RATE_GOAL_PERCENT

#: How many months the savings series covers, ending with the selected one: a year, so a
#: seasonal month (a bonus, a holiday) is weighed against the rest of the year.
SAVINGS_MONTHS = 12

#: How many months before the selected one each category's habitual spending averages.
HABITS_MONTHS = 12

#: The latest day of the month the user's first transaction can fall on for that month to count
#: in the averages. A statement rarely starts on the 1st, but one whose first transaction comes
#: later than this covers too little of its month: counted whole, it drags the averages down.
FIRST_MONTH_LAST_DAY = 7


class DashboardMonthInvalidError(ValidationError):
    """Raised when `month` isn't a valid `YYYY-MM` value."""

    code = "DASHBOARD_MONTH_INVALID"


class DashboardService:
    """Builds what the dashboard shows for a month, on the server's clock.

    `today` is injected rather than read from the system clock so every rule that depends on it
    (the month to open on for a user without data, the month in progress, its days elapsed) is
    testable with a fixed date, and one request sees one clock.
    """

    def __init__(self, repository: DashboardRepository, today: date) -> None:
        self._repository = repository
        self._today = today

    def month_view(self, user_id: str, currency: str, month: str | None = None) -> DashboardMonth:
        """The dashboard for `month` (`YYYY-MM`), or for the month it opens on.

        Without `month` it opens on the month of the user's latest transaction, so a user whose
        last import is a few weeks old lands on their data rather than on an empty month; with
        no transaction at all, on today's month.

        Raises:
            DashboardMonthInvalidError: `month` doesn't parse as `YYYY-MM`.
        """
        latest = self._repository.last_booked_date(user_id)
        if month is not None:
            current = _parse_month(month)
        elif latest is not None:
            current = month_index(latest)
        else:
            current = month_index(self._today)
        return DashboardMonth(
            month=month_key(current),
            has_data=latest is not None,
            summary=self._summary(user_id, currency, current),
            savings=self._savings(user_id, current),
            currency=currency,
        )

    def _summary(self, user_id: str, currency: str, current: int) -> DashboardSummary:
        """Totals, savings rate, MoM deltas and breakdown for the month index `current`."""
        month_start, month_end = first_of_month(current), first_of_month(current + 1)
        prev_start = first_of_month(current - 1)

        # Both months in one grouped query; a month without rows is absent, which means zero.
        buckets = self._repository.monthly_totals_by_month(user_id, prev_start, month_end)
        income, expense = buckets.get((month_start.year, month_start.month), (0, 0))
        prev_income, prev_expense = buckets.get((prev_start.year, prev_start.month), (0, 0))

        savings_rate = _safe_ratio(income - expense, income)
        prev_savings_rate = _safe_ratio(prev_income - prev_expense, prev_income)

        expense_rows = self._repository.expense_breakdown(user_id, month_start, month_end)
        by_category = [
            CategoryBreakdown(
                category_id=category_id,
                name=name,
                hue=hue,
                amount_minor=amount_minor,
                pct=(amount_minor / expense * 100) if expense > 0 else 0.0,
            )
            for category_id, name, hue, amount_minor in expense_rows
        ]

        return DashboardSummary(
            income_minor=income,
            expense_minor=expense,
            net_minor=income - expense,
            savings_rate=savings_rate,
            income_delta_pct=_delta_pct(income, prev_income),
            expense_delta_pct=_delta_pct(expense, prev_expense),
            net_delta_pct=_delta_pct(income - expense, prev_income - prev_expense),
            savings_rate_delta_pct=_savings_rate_delta_pct(
                savings_rate, prev_savings_rate, income, prev_income
            ),
            savings_rate_goal_percent=self._savings_rate_goal_percent(user_id),
            by_category=by_category,
            currency=currency,
        )

    def _savings_rate_goal_percent(self, user_id: str) -> int:
        """The user's goal, or the default before their settings row exists."""
        goal = self._repository.savings_rate_goal_percent(user_id)
        return DEFAULT_SAVINGS_RATE_GOAL_PERCENT if goal is None else goal

    def habits(self, user_id: str, currency: str, month: str) -> DashboardHabits:
        """Each category's spending in `month` (`YYYY-MM`) against its monthly average.

        The average covers the `HABITS_MONTHS` months *before* `month`, so it stays fixed while
        the month runs and a spike never softens its own gap. Months before the user's first
        counted month (`_first_counted_month`) are not counted; inside that range a month
        without spending in a category counts as zero. A category with no spending in the months
        counted has no average. `days_elapsed` is set when `month` is the month in progress on
        the server's clock.

        Raises:
            DashboardMonthInvalidError: `month` doesn't parse as `YYYY-MM`.
        """
        current = _parse_month(month)
        window_start = current - HABITS_MONTHS
        first = self._repository.first_booked_date(user_id)
        start = current if first is None else max(window_start, _first_counted_month(first))
        months_counted = max(0, current - start)

        current_key = (first_of_month(current).year, first_of_month(current).month)
        start_key = (first_of_month(start).year, first_of_month(start).month)
        rows = self._repository.expense_by_category_and_month(
            user_id, first_of_month(window_start), first_of_month(current + 1)
        )
        labels: dict[str | None, tuple[str, CategoryHue]] = {}
        month_amounts: dict[str | None, int] = {}
        history_totals: dict[str | None, int] = {}
        for category_id, name, hue, row_month, amount in rows:
            labels[category_id] = (name, hue)
            if row_month == current_key:
                month_amounts[category_id] = amount
            elif row_month >= start_key:
                history_totals[category_id] = history_totals.get(category_id, 0) + amount

        habits: list[CategoryHabit] = []
        for category_id, amount in month_amounts.items():
            name, hue = labels[category_id]
            history = history_totals.get(category_id, 0)
            average = (
                divide_rounding_half_away(history, months_counted)
                if months_counted > 0 and history > 0
                else None
            )
            habits.append(
                CategoryHabit(
                    category_id=category_id,
                    name=name,
                    hue=hue,
                    amount_minor=amount,
                    average_minor=average,
                    gap_minor=None if average is None else amount - average,
                )
            )
        # Rows with a gap first, largest gap either way; then the rows without history, by amount.
        habits.sort(
            key=lambda row: (
                row.gap_minor is None,
                -abs(row.gap_minor) if row.gap_minor is not None else -row.amount_minor,
            )
        )
        gaps = [row.gap_minor for row in habits if row.gap_minor is not None]

        return DashboardHabits(
            month=month_key(current),
            months_counted=months_counted,
            rows=habits,
            total_gap_minor=sum(gaps) if gaps else None,
            days_elapsed=self._days_elapsed(current),
            currency=currency,
        )

    def _days_elapsed(self, current: int) -> int | None:
        """Days of the month index `current` passed, today counted; `None` unless in progress."""
        return self._today.day if current == month_index(self._today) else None

    def _savings(self, user_id: str, current: int) -> DashboardSavings:
        """The savings series over the `SAVINGS_MONTHS` months ending with `current`, and its mean.

        Each point is the month's own net, not a running total. The mean covers the months of
        the window from the user's first counted month on, as the habits do, or the selected
        month alone while it is the only one; inside that range a month without transactions
        counts as zero. It keeps the month in progress as it stands, as its bar does.
        """
        months = range(current - SAVINGS_MONTHS + 1, current + 1)
        # One grouped query for the window; a month without rows is absent, i.e. zero.
        buckets = self._repository.monthly_totals_by_month(
            user_id, first_of_month(months[0]), first_of_month(current + 1)
        )
        this_month = month_index(self._today)
        series: list[SavingsPoint] = []
        for index in months:
            month_start = first_of_month(index)
            income, expense = buckets.get((month_start.year, month_start.month), (0, 0))
            series.append(
                SavingsPoint(
                    month=month_key(index),
                    saved_minor=income - expense,
                    in_progress=index == this_month,
                )
            )
        first = self._repository.first_booked_date(user_id)
        start = months[0] if first is None else min(_first_counted_month(first), current)
        counted = [
            point.saved_minor for index, point in zip(months, series, strict=True) if index >= start
        ]
        return DashboardSavings(
            series=series,
            average_minor=divide_rounding_half_away(sum(counted), len(counted)),
            months_counted=len(counted),
        )


def _first_counted_month(first: date) -> int:
    """The month index the averages start from, given the user's first transaction date.

    Its month, unless the date falls after `FIRST_MONTH_LAST_DAY`: that month holds only a
    few days of data, so the averages start with the next one.
    """
    return month_index(first) + (first.day > FIRST_MONTH_LAST_DAY)


def _parse_month(month: str) -> int:
    """Parse `YYYY-MM` into a month index.

    Raises:
        DashboardMonthInvalidError: `month` doesn't parse as `YYYY-MM`, or the widest window
            an endpoint reads around it falls outside the years `date` supports.
    """
    try:
        index = parse_month(month)
        # The habits history reaches furthest back, the next month's start furthest forward.
        first_of_month(index - HABITS_MONTHS)
        first_of_month(index + 1)
    except ValueError as exc:
        raise DashboardMonthInvalidError(f"Invalid month '{month}', expected YYYY-MM.") from exc
    return index


def _delta_pct(current: int, previous: int) -> float | None:
    """MoM percentage change; `None` when there's no previous baseline to compare against.

    Divided by the *magnitude* of the baseline, so the sign of the result is always the
    direction of the move. Net can be negative, and a signed divisor inverts it: a month going
    from −200,00 € to +100,00 € is a recovery, but `(100_00 − −200_00) / −200_00` reports
    −150 %, which the dashboard's trend pill paints red and points downwards. Income and expense
    are non-negative totals, so `abs` leaves their deltas unchanged.
    """
    if previous == 0:
        return None
    return (current - previous) / abs(previous) * 100


def _savings_rate_delta_pct(
    rate: float, prev_rate: float, income: int, prev_income: int
) -> float | None:
    """MoM change in savings rate, in points.

    `None` when either month has no income: that month has no rate, and `_safe_ratio`'s `0.0`
    stand-in would otherwise be measured as a real rate.
    """
    if income <= 0 or prev_income <= 0:
        return None
    return (rate - prev_rate) * 100


def _safe_ratio(numerator: int, denominator: int) -> float:
    """`numerator / denominator`, or `0.0` when `denominator <= 0` (no income to divide by)."""
    if denominator <= 0:
        return 0.0
    return numerator / denominator
