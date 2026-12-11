"""Response schemas for the dashboard endpoints: the month view and the habits."""

from pydantic import BaseModel

from app.features.categories.hues import CategoryHue


class CategoryBreakdown(BaseModel):
    """One top-level category's slice of the month's expense total, its subcategories included.

    `name` is an i18n key for system categories and free text for user categories, same as
    `CategoryRead.name` — the frontend resolves system keys via its own ARB entries.
    """

    category_id: str | None
    name: str

    #: The category's hue slot, resolved to a colour by the app's theme; `cat0` for the
    #: uncategorized bucket.
    hue: CategoryHue
    amount_minor: int
    pct: float


class DashboardSummary(BaseModel):
    """The monthly dashboard summary: totals, MoM deltas, and the expense breakdown."""

    income_minor: int
    expense_minor: int
    net_minor: int
    savings_rate: float
    #: MoM changes in percent; `None` when the previous month's figure is 0 (no baseline),
    #: so "no comparison" never reads as "no change".
    income_delta_pct: float | None
    expense_delta_pct: float | None
    net_delta_pct: float | None

    #: MoM change in savings rate, in percentage *points* (e.g. `0.223` → `0.204` is `-1.9`, not
    #: `-8.5`), so the frontend can show it directly beside the ratio without rescaling. `None`
    #: when either month has no income, since a month without income has no rate.
    savings_rate_delta_pct: float | None

    #: The user's savings-rate goal in whole percent (`PATCH /settings`), what the rate's
    #: repère measures against.
    savings_rate_goal_percent: int
    by_category: list[CategoryBreakdown]
    currency: str


class SavingsPoint(BaseModel):
    """One month on the savings chart."""

    #: `YYYY-MM`.
    month: str

    #: What the month put aside: its own net (income − expense), not a running total, so each
    #: bar answers "how much did I save that month". Negative when the month spent more than
    #: it earned.
    saved_minor: int

    #: Whether this is the month in progress on the server's clock: its figure is not final
    #: yet, so the chart draws it as provisional.
    in_progress: bool


class CategoryHabit(BaseModel):
    """One top-level category's spending in the month against its own monthly average.

    The category is bucketed exactly as in `CategoryBreakdown` (subcategories rolled up,
    transfers excluded, one uncategorised bucket), with the same `name` and `hue` rules.
    """

    category_id: str | None
    name: str
    hue: CategoryHue

    #: The month's spending, a positive magnitude like `CategoryBreakdown.amount_minor`.
    amount_minor: int

    #: Mean monthly spending over the months counted (`DashboardHabits.months_counted`),
    #: a positive magnitude rounded to the minor unit, halves away from zero. `null` when the
    #: category had no spending in those months: no history, not a zero average.
    average_minor: int | None

    #: `amount_minor − average_minor`: positive when the month spent more than usual. `null`
    #: with no average.
    gap_minor: int | None


class DashboardHabits(BaseModel):
    """« Par rapport à vos habitudes »: each category's month against its usual spending."""

    #: The selected month, `YYYY-MM`.
    month: str

    #: How many months the averages cover: the 12 before the selected month, fewer for a user
    #: whose first transaction is more recent, `0` when there is no earlier month of data. The
    #: month of the first transaction counts only when that transaction falls in its first
    #: seven days: a later start covers too little of the month.
    months_counted: int

    #: One row per top-level category with spending in the month. Rows with a gap come first,
    #: by the size of the gap (rises and falls mixed), then the rows without history, by
    #: amount. Not truncated: the panel's row limit is the app's to apply.
    rows: list[CategoryHabit]

    #: The sum of every row's `gap_minor`, the rows without an average left out; `null` when
    #: no row has an average.
    total_gap_minor: int | None

    #: How many days of the month have passed when it is the month in progress on the server's
    #: clock (today counted), `null` for any other month.
    days_elapsed: int | None
    currency: str


class DashboardSavings(BaseModel):
    """« Épargne mensuelle »: what each month put aside over the year ending with the month."""

    #: The 12 months ending with the selected one, oldest first. A month without transactions
    #: is a zero point, not a missing one.
    series: list[SavingsPoint]

    #: The mean of the last `months_counted` points of `series`, the month in progress counted
    #: as it stands: the card's headline and the chart's reference line. Rounded to the minor
    #: unit, halves away from zero.
    average_minor: int

    #: How many months the average covers: from the user's first counted month on, as in
    #: `DashboardHabits.months_counted`, but up to the selected month included; at least 1, and
    #: 12 for a user without transactions.
    months_counted: int


class DashboardMonth(BaseModel):
    """Everything the dashboard shows for one month, but the habits and the upcoming charges.

    Without a requested month it opens on the latest month with data, or the current one on the
    server's clock for a user with none, so the app never has to work out where to start.
    """

    #: The month shown, `YYYY-MM`: the requested one, or the one the dashboard opens on.
    month: str

    #: Whether the user has any transaction at all, whatever the month. Without one the app
    #: shows its empty state.
    has_data: bool

    summary: DashboardSummary
    savings: DashboardSavings
    currency: str
