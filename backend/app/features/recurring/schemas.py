"""Pydantic I/O for the recurring feature, and the vocabularies the column values come from."""

from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.features.transactions.schemas import TransactionRead

#: Every value `recurring_series.cadence` may carry. `irregular` exists for user-declared series
#: only: the detector emits a series when it recognises a rhythm and nothing otherwise, so it
#: never produces one.
Cadence = Literal["weekly", "monthly", "quarterly", "yearly", "irregular"]

#: The subset detection can conclude — the four bands a median gap is classified into.
DetectedCadence = Literal["weekly", "monthly", "quarterly", "yearly"]

#: Lifecycle of a series. `dismissed` and `cancelled` are the user's word on it, which is why
#: re-detection leaves both alone.
SeriesStatus = Literal["detected", "confirmed", "dismissed", "cancelled"]

#: How sure a preview is that its transactions make a series (see `preview.grade`).
PreviewConfidence = Literal["high", "medium", "low"]

#: Why a preview graded as it did. i18n keys: the client words them, the server never does.
PreviewReason = Literal[
    "occurrences",
    "cadence_weekly",
    "cadence_monthly",
    "cadence_quarterly",
    "cadence_yearly",
    "amount_stable",
    "amount_changed",
    "amount_outside_tolerance",
    "gap_outside_tolerance",
    "too_few_occurrences",
    "no_rhythm",
]


class DetectRequest(BaseModel):
    """Ask for a detection pass, over one account or over all of them."""

    account_id: str | None = None


class DetectionResultRead(BaseModel):
    """What a detection pass did. Series it deliberately left alone count in neither number."""

    created_count: int
    updated_count: int


class SeriesRead(BaseModel):
    """A recurring series as returned by the API.

    `merchant_key` is deliberately absent: it is a machine key the detector groups on, not
    something the panel shows or the client may edit.
    """

    model_config = ConfigDict(from_attributes=True)

    id: str
    account_id: str
    label: str
    category_id: str | None
    cadence: Cadence
    #: Signed, so negative — a subscription is an outflow.
    expected_amount_minor: int
    currency: str
    first_seen_date: date
    last_seen_date: date
    next_expected_date: date
    status: SeriesStatus
    is_manual: bool
    #: Put away by the user: listed only on `?archived=true`, left out of the summary and of
    #: detection.
    archived: bool
    #: Signed step in `expected_amount_minor`; a price *rise* on an outflow is negative.
    price_change_minor: int | None
    price_changed_at: date | None
    #: The user edited the amount, so detection leaves it alone until cleared through `PATCH`.
    amount_set_by_user: bool = False
    #: The same for the cadence.
    cadence_set_by_user: bool = False
    #: The rule whose logo this series shows (`GET /rules/{id}/logo`); ``None`` shows the
    #: monogram. The first enabled rule, by priority, that has a logo and matches its latest charge.
    logo_rule_id: str | None = None
    #: When that logo last changed, so a client can cache the picture by it.
    logo_updated_at: datetime | None = None
    created_at: datetime
    updated_at: datetime


class OccurrenceRead(BaseModel):
    """One occurrence of a series, carrying the transaction it was deduced from.

    The transaction is embedded rather than referenced by id: the detail screen exists to show
    the user the evidence behind a deduction, and a second round trip per occurrence would make
    that evidence optional in practice.
    """

    id: str
    created_at: datetime
    transaction: TransactionRead


class SeriesDetailRead(SeriesRead):
    """A series plus the occurrence history it was built from, newest first."""

    occurrences: list[OccurrenceRead]


class SeriesCreate(BaseModel):
    """Payload declaring a subscription the detector has not found.

    No `status`: a declared series starts in the same `detected` state as any other, so the
    whole lifecycle matrix applies to it uniformly.
    """

    label: str = Field(min_length=1, max_length=255)
    account_id: str
    expected_amount_minor: int = Field(
        description=(
            "Signed minor units, so negative for the ordinary case of a subscription. "
            "Not constrained to negatives: the sign is the client's "
            "statement about the charge, not something this endpoint may overrule."
        )
    )
    cadence: Cadence
    category_id: str | None = None
    transaction_ids: list[str] = Field(
        min_length=1,
        description=(
            "Transactions to link as the series' first occurrences, typically the ones ticked "
            "in a preview. Each must be an outflow of `account_id` not already in a series. The "
            "series' key and observed dates and count are taken from them: a series always "
            "starts from real charges, so detection can keep it up to date."
        ),
    )


class SeriesUpdate(BaseModel):
    """Patch payload for a series.

    Omitted fields are left alone; `None` is indistinguishable from absent, as everywhere else
    in this API, so clearing a category is not expressible here.

    When `cadence` changes, `median_interval_days` and `next_expected_date` are kept if the
    stored median fits the new cadence's band: on a detected series they are observations, and
    the nominal length of a cadence would overwrite what the ledger actually shows. A median
    outside that band (or irregular's 0) is replaced by the new cadence's nominal interval, and
    the next date recomputed from the last charge. Changing to `irregular` keeps both.

    Changing `cadence` or `expected_amount_minor` pins it: detection leaves it alone from then
    on. `false` in `cadence_set_by_user` / `amount_set_by_user` hands it back, and the series'
    account is re-detected at once so the response carries the detected value.
    """

    label: str | None = Field(default=None, min_length=1, max_length=255)
    category_id: str | None = None
    cadence: Cadence | None = None
    expected_amount_minor: int | None = None
    status: SeriesStatus | None = None
    #: Only `false` (hand back to detection): a value is pinned by changing it.
    amount_set_by_user: Literal[False] | None = None
    cadence_set_by_user: Literal[False] | None = None


class NextCharge(BaseModel):
    """The soonest charge ahead, ready to print — « Netflix — demain · 15,49 € · 15/05/2026 »."""

    series_id: str
    label: str
    #: Signed, like every other amount here.
    amount_minor: int
    due_on: date


class PriceIncrease(BaseModel):
    """A recent price rise on a series."""

    series_id: str
    #: Signed step, so negative on an outflow that grew.
    delta_minor: int
    changed_at: date


class MissedCharge(BaseModel):
    """A charge that has not landed long enough after its due date to be worth reporting.

    `days_late` travels with `expected_on` because the panel prints « 9 jours de retard »: a
    date alone would make the client measure lateness against its own clock.
    """

    series_id: str
    expected_on: date
    days_late: int


class RecurringSummary(BaseModel):
    """The three summary cards of the subscriptions panel, plus the signals the rows carry.

    Every field is computed server-side rather than re-derived by the client from the list, so
    the burden, the counts, and the exclusions can never disagree with each other.
    """

    #: Every non-dismissed, non-cancelled series normalised to a monthly figure and summed.
    #: Signed, so negative; `irregular` series are excluded, having no period
    #: to normalise from.
    monthly_total_minor: int
    #: Non-dismissed, non-cancelled series — what the panel calls « Abonnements actifs ».
    active_count: int
    #: One entry per cadence, zeros included, over the same set as `active_count`.
    cadence_counts: dict[str, int]
    next_charge: NextCharge | None
    price_increases: list[PriceIncrease]
    missed: list[MissedCharge]
    currency: str


class UpcomingCharge(BaseModel):
    """A charge still due this month, ready to print — « 22 mai · −17,99 € »."""

    series_id: str
    label: str
    #: Signed, like every other amount here.
    amount_minor: int
    due_on: date
    #: Signed step of a recent price rise (negative on an outflow that grew), the same signal as
    #: the summary's `price_increases`; `None` when the price has not risen recently.
    price_increase_minor: int | None = None
    #: The rule whose logo the series shows, as on `SeriesRead`; ``None`` shows the monogram.
    logo_rule_id: str | None = None
    logo_updated_at: datetime | None = None


class UpcomingMissedCharge(BaseModel):
    """A missed charge, by the summary's `missed` rule, printed as « Attendu le 5 mai »."""

    series_id: str
    label: str
    #: Signed. Shown, but never counted in `UpcomingCharges.total_minor`.
    amount_minor: int
    expected_on: date
    days_late: int
    logo_rule_id: str | None = None
    logo_updated_at: datetime | None = None


class UpcomingCharges(BaseModel):
    """The dashboard's « À venir »: what the active series will still charge this month.

    Always the current month, whatever month the dashboard shows.
    """

    #: The last day of the current month, the end of the window.
    through: date
    #: Every charge in `charges`, summed. Signed, so negative; missed charges are left out.
    total_minor: int
    #: Due from today to `through` included, soonest first.
    charges: list[UpcomingCharge]
    #: Overdue past their tolerance with no charge since, oldest first.
    missed: list[UpcomingMissedCharge]
    currency: str


class MergeSuggestionRead(BaseModel):
    """Two series that look like one subscription under two labels.

    `target` is the one still charging, kept by a merge; `source` folds into it.
    """

    target: SeriesRead
    source: SeriesRead


class MergeRequest(BaseModel):
    """Fold `source_id` into the series in the path."""

    source_id: str


class MergeDismissRequest(BaseModel):
    """Two series the user says are distinct subscriptions."""

    target_id: str
    source_id: str


class PreviewRequest(BaseModel):
    """Ask what series one transaction would start."""

    transaction_id: str


class SeriesPreview(BaseModel):
    """The series a transaction and its matches would make, before anything is saved."""

    confidence: PreviewConfidence
    reasons: list[PreviewReason]
    #: `irregular` when the confidence is `low`: no rhythm was found.
    cadence: Cadence
    label: str
    #: Signed, so negative — a subscription is an outflow.
    expected_amount_minor: int
    currency: str
    account_id: str
    #: The matching transactions, oldest first, the one the preview started from included.
    transactions: list[TransactionRead]


class RecurringPreviewRead(BaseModel):
    """Exactly one of `series` and `preview` is set.

    `series` when the transaction already belongs to a series, or its merchant is already
    tracked by one — the client offers that series instead of proposing a second one. In the
    second case `addable_transactions` lists the charges that series does not hold yet, the one
    the preview started from included, oldest first; it is empty in the first.
    """

    series: SeriesRead | None = None
    preview: SeriesPreview | None = None
    addable_transactions: list[TransactionRead] = Field(default_factory=list)


class AttachRequest(BaseModel):
    """Transactions to add to an existing series as occurrences."""

    transaction_ids: list[str] = Field(min_length=1)
