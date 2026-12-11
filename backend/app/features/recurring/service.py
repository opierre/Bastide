"""Business logic for recurring series: the detection pass, and the lifecycle above it.

Two services, because they answer to different rules. `RecurringDetectionService` runs the
detector and persists what it found, under idempotence and the primacy of user intent:
running detection twice over unchanged history must leave the same rows
behind as running it once, and must never talk back to a user who has already had their say.
`RecurringService` *is* the user — listing, editing, the status lifecycle, and the read-time
summary — and its only constraint is that the states it writes are states the lifecycle allows.
"""

import unicodedata
from collections import Counter
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import date, timedelta
from itertools import pairwise
from statistics import median_low

from sqlalchemy.orm import Session

from app.core.errors import ConflictError, NotFoundError, ValidationError
from app.core.money import divide_rounding_half_away
from app.core.months import last_of_month, month_index
from app.features.accounts.service import AccountService
from app.features.categories.repository import CategoryRepository
from app.features.categories.service import require_assignable
from app.features.recurring.detector import (
    INTERVAL_TOLERANCE_FLOOR_DAYS,
    INTERVAL_TOLERANCE_PERCENT,
    SeriesCandidate,
    amount_baseline,
    classify_cadence,
)
from app.features.recurring.detector import detect as detect_candidates
from app.features.recurring.identity import SeriesIdentity, Side
from app.features.recurring.models import RecurringOccurrence, RecurringSeries
from app.features.recurring.normalize import label_key, merchant_key
from app.features.recurring.preview import grade
from app.features.recurring.repository import RecurringRepository
from app.features.recurring.schemas import (
    MissedCharge,
    NextCharge,
    OccurrenceRead,
    PriceIncrease,
    RecurringPreviewRead,
    RecurringSummary,
    SeriesCreate,
    SeriesDetailRead,
    SeriesPreview,
    SeriesRead,
    SeriesStatus,
    SeriesUpdate,
    UpcomingCharge,
    UpcomingCharges,
    UpcomingMissedCharge,
)
from app.features.recurring.similarity import amounts_close, keys_alike
from app.features.rules.logos import RuleLogoResolver
from app.features.rules.repository import RuleRepository
from app.features.transactions.ledger import is_card_settlement
from app.features.transactions.models import Transaction
from app.features.transactions.read_model import ReadPresenter
from app.features.transactions.repository import TransactionRepository
from app.features.transactions.schemas import TransactionPage
from app.features.transactions.service import TransactionNotFoundError

#: The status a newly detected series starts in — the detector has found it, the user has not
#: yet said anything about it.
INITIAL_STATUS: SeriesStatus = "detected"

#: Statuses that are the user's verdict on a series. Re-detection never resurrects one: a
#: dismissed series would come straight back on the next import, and a cancelled subscription
#: still has all of its history sitting in the ledger to be re-detected from.
FROZEN_STATUSES: frozenset[str] = frozenset({"dismissed", "cancelled"})


@dataclass(frozen=True, slots=True)
class DetectionResult:
    """What one pass did. Series it deliberately left alone count in neither number."""

    created_count: int
    updated_count: int


@dataclass(frozen=True, slots=True)
class ActiveView:
    """The user's active, unarchived series, when each is next due, and which missed a charge.

    The one read `summary` and `upcoming` both derive from, built once per request so each
    loads the series and scans the ledger once. Never cached across requests.
    """

    series: list[RecurringSeries]
    next_due: dict[str, date]
    missed: list[MissedCharge]


class RecurringDetectionService:
    """Runs detection over a user's transactions and upserts the series it finds."""

    def __init__(
        self,
        repository: RecurringRepository,
        transactions: TransactionRepository,
        accounts: AccountService,
        db: Session,
    ) -> None:
        self._repository = repository
        self._transactions = transactions
        self._accounts = accounts
        # The pass writes series and occurrence links that only make sense together, so the
        # service — not the repository — owns when they land.
        self._db = db

    def detect(self, user_id: str, account_id: str | None = None) -> DetectionResult:
        """Detect the user's recurring series, over one account or over all of them.

        Args:
            user_id: the owner; every read and write below is scoped to them.
            account_id: narrows the pass to one account; `None` covers every account.

        Raises:
            AccountNotFoundError: `account_id` is set and is not one of the user's accounts.
        """
        if account_id is not None:
            self._accounts.get(user_id, account_id)

        # Labels the user merged into another series group with it, so a merge holds across
        # every later import instead of the merged-away series coming straight back.
        identity = SeriesIdentity.for_user(self._repository, user_id)
        # A merge can join two accounts: a pass over one of them must see the other's charges
        # too, or it would rebuild the merged series from half its history.
        scope = None if account_id is None else identity.linked_accounts(account_id)

        transactions = [
            transaction
            for transaction in self._transactions.list_all_for_user(
                user_id, account_id=account_id if scope == {account_id} else None
            )
            if not _is_card_settlement(transaction)
            and (scope is None or transaction.account_id in scope)
        ]
        existing = {
            (series.account_id, series.merchant_key): series
            for series in self._repository.list_for_user(user_id)
            if scope is None or series.account_id in scope
        }

        created_count = 0
        updated_count = 0
        written: list[tuple[RecurringSeries, SeriesCandidate]] = []
        for candidate in detect_candidates(transactions, identity.side):
            series = existing.get((candidate.account_id, candidate.merchant_key))
            if series is None:
                series = _new_series(user_id, candidate)
                self._repository.stage(series)
                created_count += 1
            elif _is_frozen(series):
                continue
            else:
                _refresh(series, candidate)
                updated_count += 1
            written.append((series, candidate))

        self._link_occurrences(written)
        updated_count += self._extend_manual_series(list(existing.values()), transactions, identity)
        self._db.commit()
        return DetectionResult(created_count=created_count, updated_count=updated_count)

    def _extend_manual_series(
        self,
        series_rows: list[RecurringSeries],
        transactions: list[Transaction],
        identity: SeriesIdentity,
    ) -> int:
        """Link new charges to the hand-created series they belong to, and refresh what they show.

        A series the user created from its charges is tracked under the key those charges share,
        so a later charge under that key, or under an alias of it, is the same subscription
        coming round again. It is linked the way detection links a detected series' charges —
        only when no series holds it yet — and the series' observed columns are recomputed from
        its whole history. Nothing is ever unlinked: every link already there was ticked or
        added by the user, tolerances or not.

        A dismissed, cancelled or archived series is left exactly as it is.

        Returns:
            How many series gained an occurrence.
        """
        tracked = {
            series.id: series
            for series in series_rows
            if series.is_manual and series.status not in FROZEN_STATUSES and not series.archived
        }
        if not tracked:
            return 0

        charges: dict[str, list[Transaction]] = {}
        for transaction in transactions:
            if transaction.amount_minor >= 0:
                continue
            owner = identity.owner(transaction)
            if owner in tracked:
                charges.setdefault(owner, []).append(transaction)
        if not charges:
            return 0

        # Flushed so the links this pass just staged for detected series count as claimed.
        self._repository.flush()
        claimed = self._repository.linked_transaction_ids(
            [transaction.id for group in charges.values() for transaction in group]
        )
        fresh = {
            series_id: new
            for series_id, group in charges.items()
            if (new := [t for t in group if t.id not in claimed])
        }
        histories = self._repository.occurrence_transactions(list(fresh))
        for series_id, new in fresh.items():
            series = tracked[series_id]
            history = histories.get(series_id, [])
            for transaction in new:
                self._repository.stage_occurrence(
                    RecurringOccurrence(series_id=series.id, transaction_id=transaction.id)
                )
            _observe(series, sorted([*history, *new], key=lambda t: (t.booked_date, t.id)))
        return len(fresh)

    def _link_occurrences(self, written: list[tuple[RecurringSeries, SeriesCandidate]]) -> None:
        """Replace the occurrence links of every series this pass wrote.

        Deletes first and in bulk, because a transaction may have moved between two series in
        this same pass and the unique constraint on `transaction_id` would catch the insert
        before the delete that made room for it.
        """
        # Flushed so newly staged series have the ids the links point at.
        self._repository.flush()
        self._repository.delete_occurrences_for_series([series.id for series, _ in written])
        self._repository.flush()

        candidate_ids = [
            transaction_id
            for _, candidate in written
            for transaction_id in candidate.transaction_ids
        ]
        # Whatever is still linked belongs to a series this pass left alone — manual, dismissed
        # or cancelled — and that link is the user's, not the detector's, to break.
        claimed = self._repository.linked_transaction_ids(candidate_ids)
        for series, candidate in written:
            for transaction_id in candidate.transaction_ids:
                if transaction_id in claimed:
                    continue
                self._repository.stage_occurrence(
                    RecurringOccurrence(series_id=series.id, transaction_id=transaction_id)
                )


def _is_card_settlement(transaction: Transaction) -> bool:
    """Whether ``transaction`` is a deferred-debit card's monthly settlement.

    Kept out of detection: it lands every month, and a user whose card spending is steady
    pays a near-constant sum, so it passes for a subscription — but it is the total of that
    month's purchases, not a service anyone subscribed to. The ledger's `is_card_settlement`
    filter, by category key: other transfers, a monthly savings transfer say, stay in.
    """
    return is_card_settlement(transaction.category)


def _is_frozen(series: RecurringSeries) -> bool:
    """True for a series a detection candidate must not write to.

    An archived series is put away with the history it had: detection neither refreshes it nor,
    since it still holds its key, creates another in its place. It comes back as it was left.

    A manual series is still extended by `_extend_manual_series`, but only its observed columns
    and only with new links; a candidate's view of it would overwrite what the user declared.
    """
    return series.is_manual or series.archived or series.status in FROZEN_STATUSES


def _new_series(user_id: str, candidate: SeriesCandidate) -> RecurringSeries:
    """A series row for a candidate seen for the first time."""
    return RecurringSeries(
        user_id=user_id,
        account_id=candidate.account_id,
        merchant_key=candidate.merchant_key,
        label=candidate.label,
        cadence=candidate.cadence,
        median_interval_days=candidate.median_interval_days,
        expected_amount_minor=candidate.expected_amount_minor,
        currency=candidate.currency,
        first_seen_date=candidate.first_seen_date,
        last_seen_date=candidate.last_seen_date,
        next_expected_date=candidate.next_expected_date,
        occurrence_count=candidate.occurrence_count,
        status=INITIAL_STATUS,
        is_manual=False,
        price_change_minor=candidate.price_change_minor,
        price_changed_at=candidate.price_changed_at,
    )


def _refresh(series: RecurringSeries, candidate: SeriesCandidate) -> None:
    """Write the observed fields of ``candidate`` onto an existing series.

    Only the observations: `label`, `category_id` and `status` are left exactly as they are,
    because by the time a series has been seen once they may be the user's answer and there is
    no signal here that could tell an edited one from an untouched one. `cadence` and
    `expected_amount_minor` are observations too, until the user changes them (#631).

    `price_change_minor` is written even when it is `None`. It describes what the current
    history shows, not a log of every step ever taken, so leaving a stale value behind would
    make a second pass over unchanged rows disagree with the first.
    """
    if not series.cadence_set_by_user:
        series.cadence = candidate.cadence
    series.median_interval_days = candidate.median_interval_days
    if not series.amount_set_by_user:
        series.expected_amount_minor = candidate.expected_amount_minor
    series.currency = candidate.currency
    series.first_seen_date = candidate.first_seen_date
    series.last_seen_date = candidate.last_seen_date
    series.next_expected_date = candidate.next_expected_date
    series.occurrence_count = candidate.occurrence_count
    series.price_change_minor = candidate.price_change_minor
    series.price_changed_at = candidate.price_changed_at


def _observe(series: RecurringSeries, history: list[Transaction]) -> None:
    """Write what ``history``, oldest first, shows onto a hand-created series.

    Only the observed columns. `label`, `category_id`, `cadence`, `expected_amount_minor` and
    `status` are what the user declared, and an `irregular` series keeps its interval, since
    having none is what the user said about it.

    A price change records the step and its date, so the price-increase signal and the price
    history pick it up, but leaves `expected_amount_minor` alone: on a manual series that amount
    is the user's word, not the detector's baseline, and the signal is there to prompt them to
    change it. The step is judged as detection judges it (`amount_baseline`). When the history
    no longer agrees on one amount or one step — say a second price change — the step already
    recorded is kept rather than cleared, so the rise stays visible for as long as the summary
    considers it news.
    """
    first, last = history[0].booked_date, history[-1].booked_date
    if series.cadence != "irregular":
        gaps = [(b.booked_date - a.booked_date).days for a, b in pairwise(history)]
        if gaps:
            series.median_interval_days = median_low(gaps)
    series.first_seen_date = first
    series.last_seen_date = last
    series.next_expected_date = last + timedelta(days=series.median_interval_days)
    series.occurrence_count = len(history)
    baseline = amount_baseline([transaction.amount_minor for transaction in history])
    if baseline is not None:
        step = baseline.price_change_minor
        series.price_change_minor = step
        series.price_changed_at = (
            history[baseline.run_start].booked_date if step is not None else None
        )


class SeriesNotFoundError(NotFoundError):
    """Raised when a series doesn't exist or doesn't belong to the caller."""

    code = "RECURRING_SERIES_NOT_FOUND"


class SeriesAlreadyTrackedError(ConflictError):
    """Raised when a declared series would collide with one already tracked in that account."""

    code = "RECURRING_SERIES_EXISTS"


class PreviewInflowError(ValidationError):
    """Raised when a preview is asked for an inflow: a subscription is something paid."""

    code = "RECURRING_PREVIEW_INFLOW"


class SeriesTransactionsInvalidError(ValidationError):
    """Raised when a transaction to link is unknown, on another account, or an inflow."""

    code = "RECURRING_TRANSACTIONS_INVALID"


class TransactionAlreadyLinkedError(ConflictError):
    """Raised when a transaction to link already belongs to a series."""

    code = "RECURRING_TRANSACTION_LINKED"


class InvalidSeriesTransitionError(ConflictError):
    """Raised when a status change is not one the lifecycle allows."""

    code = "RECURRING_INVALID_TRANSITION"


#: The lifecycle, exhaustively. `detected` is where both detection and a user declaration start;
#: `dismissed` is the end of the line — the detector never revives it (`FROZEN_STATUSES`) and
#: nothing else may either, because a "no" undoable by a stray patch is not an answer.
#: `cancelled → confirmed` exists for the user who resubscribes. Anything absent here is a 409
#: rather than a silent no-op: a client asking for a transition the panel never offers is
#: mistaken about the series' state, and writing the state it imagined would hide that.
LEGAL_TRANSITIONS: dict[str, frozenset[str]] = {
    "detected": frozenset({"confirmed", "dismissed"}),
    "confirmed": frozenset({"cancelled", "dismissed"}),
    "cancelled": frozenset({"confirmed"}),
    "dismissed": frozenset(),
}

#: Statuses a series still counts as running under: everything the user has not ruled out.
#: `cancelled` is a subscription that existed and ended, so it stays listed and counted on its
#: own line, but never enters the burden.
ACTIVE_STATUSES: frozenset[str] = frozenset({"detected", "confirmed"})

#: The interval a series created by hand starts with while its charges cannot measure one: a
#: single charge has no gap. `irregular` gets none — that is what irregular means — so its
#: `next_expected_date` is a placeholder the date-derived signals skip rather than a claim
#: about when it will be charged.
NOMINAL_INTERVAL_DAYS: dict[str, int] = {
    "weekly": 7,
    "monthly": 30,
    "quarterly": 91,
    "yearly": 365,
    "irregular": 0,
}

#: Numerator and denominator converting one cadence's charge to a monthly figure.
#: `irregular` is absent: a series with no period has no monthly equivalent,
#: and inventing one would put a number the user never agreed to into the burden.
MONTHLY_FACTORS: dict[str, tuple[int, int]] = {
    "weekly": (52, 12),
    "monthly": (1, 1),
    "quarterly": (1, 3),
    "yearly": (1, 12),
}

#: How long a price rise stays news. Past a quarter it is simply what the subscription costs.
PRICE_INCREASE_WINDOW_DAYS = 90


def monthly_equivalent_minor(amount_minor: int, cadence: str) -> int | None:
    """``amount_minor`` charged at ``cadence`` as a monthly figure, or `None` if it has none.

    Integer minor units throughout: the conversion is one exact rational
    multiplication rounded once, never a float that would carry its own error into a sum.
    """
    factors = MONTHLY_FACTORS.get(cadence)
    if factors is None:
        return None
    numerator, denominator = factors
    return divide_rounding_half_away(amount_minor * numerator, denominator)


def missed_tolerance_days(median_interval_days: int) -> int:
    """How late a charge may be before it counts as missed, for a series of this interval.

    The detector's own gap tolerance, reused deliberately: a charge still
    within the spread detection accepts between two occurrences has not gone missing, it has
    landed on a working day.
    """
    return max(
        INTERVAL_TOLERANCE_FLOOR_DAYS,
        median_interval_days * INTERVAL_TOLERANCE_PERCENT // 100,
    )


class RecurringService:
    """The user-facing surface over series: listing, detail, lifecycle, and the summary.

    Separate from `RecurringDetectionService` because the two answer to different rules. That
    one is a batch pass that must never contradict the user; this one *is* the user, and its
    only constraint is that the states it writes are states the lifecycle allows.
    """

    def __init__(
        self,
        repository: RecurringRepository,
        transactions: TransactionRepository,
        accounts: AccountService,
        categories: CategoryRepository,
        rules: RuleRepository,
    ) -> None:
        self._repository = repository
        self._transactions = transactions
        self._accounts = accounts
        self._categories = categories
        # Read only to find the logo each series and transaction shows.
        self._rules = rules

    def list_for_user(
        self,
        user_id: str,
        *,
        status: str | None = None,
        account_id: str | None = None,
        archived: bool = False,
    ) -> list[SeriesRead]:
        """The user's series, soonest charge first.

        Args:
            archived: `False` lists the live series, `True` only the archived ones.

        Raises:
            AccountNotFoundError: `account_id` is set and is not one of the user's accounts.
        """
        if account_id is not None:
            self._accounts.get(user_id, account_id)
        series = self._repository.list_for_user(
            user_id, account_id=account_id, status=status, archived=archived
        )
        return self.present(user_id, series)

    def get(self, user_id: str, series_id: str) -> RecurringSeries:
        """One series the user owns.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
        """
        series = self._repository.get_for_user(series_id, user_id)
        if series is None:
            raise SeriesNotFoundError("Recurring series not found.")
        return series

    def detail(self, user_id: str, series_id: str) -> SeriesDetailRead:
        """A series with the transactions it was deduced from, newest first.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
        """
        series = self.get(user_id, series_id)
        occurrences = self._repository.list_occurrences(series.id)
        presenter = self._presenter(user_id)
        transactions = presenter.transactions(transaction for _, transaction in occurrences)
        return SeriesDetailRead(
            **self._series_reads(presenter, [series])[0].model_dump(),
            occurrences=[
                OccurrenceRead(
                    id=occurrence.id, created_at=occurrence.created_at, transaction=transaction
                )
                for (occurrence, _), transaction in zip(occurrences, transactions, strict=True)
            ],
        )

    def present(self, user_id: str, series: Sequence[RecurringSeries]) -> list[SeriesRead]:
        """These series as the API returns them, in the same order, each with its logo.

        Takes series already fetched for ``user_id``, so it is user-scoped through them.
        """
        return self._series_reads(self._presenter(user_id), series)

    def _presenter(self, user_id: str) -> ReadPresenter:
        return ReadPresenter(RuleLogoResolver(self._rules, user_id).fill, self._repository)

    def _series_reads(
        self, presenter: ReadPresenter, series: Sequence[RecurringSeries]
    ) -> list[SeriesRead]:
        """The series as responses, each showing the logo its latest charge would."""
        return presenter.series(series, self._latest_charges(series))

    def _latest_charges(self, series: Sequence[RecurringSeries]) -> dict[str, Transaction]:
        """The most recent charge of each of these series, keyed by series id.

        What a rule reads to give a series its logo.
        """
        return self._repository.latest_charges([s.id for s in series])

    def create(self, user_id: str, data: SeriesCreate) -> SeriesRead:
        """Create a series from the charges the user ticked in a preview.

        Those transactions become its occurrences and the observed columns are theirs. A series
        is never created without them: it would be keyed on a typed name no charge is booked
        under, so detection could never keep it up to date. `is_manual` keeps detection from
        overwriting what the user declared; the series still gains later charges under its key
        in a detection pass.

        Raises:
            AccountNotFoundError: the account is not one of the user's.
            CategoryInvalidError: `category_id` is set and is not one the caller may assign.
            SeriesTransactionsInvalidError: a transaction to link is unknown, on another
                account, or an inflow.
            TransactionAlreadyLinkedError: a transaction to link already belongs to a series.
            SeriesAlreadyTrackedError: that account already tracks a series under this name.
        """
        account = self._accounts.get(user_id, data.account_id)
        if data.category_id is not None:
            require_assignable(self._categories, user_id, data.category_id)
        selected = self._selected_transactions(user_id, account.id, data.transaction_ids)
        # Keyed on the charges themselves rather than on the label, so a later detection pass
        # finds this series under the key it groups them by instead of creating a second one.
        key, alias_keys = _keys_for(
            account.id, selected, SeriesIdentity.for_user(self._repository, user_id)
        )
        existing = self._repository.get_by_merchant_key(user_id, account.id, key)
        if existing is not None:
            raise SeriesAlreadyTrackedError(
                "This account already tracks a subscription under that name.",
                details={"series_id": existing.id},
            )

        series = RecurringSeries(
            user_id=user_id,
            account_id=account.id,
            merchant_key=key,
            label=data.label,
            category_id=data.category_id,
            cadence=data.cadence,
            expected_amount_minor=data.expected_amount_minor,
            currency=account.currency,
            status=INITIAL_STATUS,
            is_manual=True,
        )
        _seed_observations(series, data.cadence, selected)
        created = self._repository.add_with_occurrences(
            series, [transaction.id for transaction in selected], alias_keys
        )
        return self.present(user_id, [created])[0]

    def preview(self, user_id: str, transaction_id: str) -> RecurringPreviewRead:
        """What series ``transaction_id`` would start, graded, or the series it is already in.

        The matches are the same account's outflows under the transaction's merchant key, plus
        the near matches `similarity` would call one merchant at a close amount. Transactions
        already in a series are left out: they cannot be linked twice.

        Returns:
            The series when the transaction already belongs to one, or when its merchant is
            already tracked — then with the charges that series could still take; the graded
            proposal otherwise.

        Raises:
            TransactionNotFoundError: no such transaction, or it belongs to another user.
            PreviewInflowError: the transaction is an inflow.
        """
        seed = self._transactions.get_by_id_for_user(transaction_id, user_id)
        if seed is None:
            raise TransactionNotFoundError("Transaction not found.")
        if seed.amount_minor >= 0:
            raise PreviewInflowError(
                "Only an outflow can be marked as recurring.",
                details={"transaction_id": seed.id},
            )
        presenter = self._presenter(user_id)
        linked = self._repository.series_for_transaction(seed.id, user_id)
        if linked is not None:
            return RecurringPreviewRead(series=self._series_reads(presenter, [linked])[0])

        identity = SeriesIdentity.for_user(self._repository, user_id)
        key = merchant_key(seed)
        tracked_side = identity.side(seed)
        tracked = self._repository.get_by_merchant_key(user_id, *tracked_side)

        outflows = self._repository.list_unlinked_outflows_for_user(
            user_id, account_id=seed.account_id
        )
        if tracked is not None:
            # The same notion of "this series' charges" as detection: the key, or one merged
            # into it.
            matches = [
                transaction
                for transaction in outflows
                if identity.side(transaction) == tracked_side
            ]
            return RecurringPreviewRead(
                series=self._series_reads(presenter, [tracked])[0],
                addable_transactions=presenter.transactions(_with_seed(matches, seed)),
            )

        matches = [
            transaction
            for transaction in outflows
            if _matches(seed, key, transaction, merchant_key(transaction))
        ]
        graded = grade(_with_seed(matches, seed))
        return RecurringPreviewRead(
            preview=SeriesPreview(
                confidence=graded.confidence,
                reasons=list(graded.reasons),
                cadence=graded.cadence,
                label=graded.label,
                expected_amount_minor=graded.expected_amount_minor,
                currency=seed.currency,
                account_id=seed.account_id,
                transactions=presenter.transactions(graded.transactions),
            )
        )

    def attach(self, user_id: str, series_id: str, transaction_ids: list[str]) -> SeriesRead:
        """Add transactions to an existing series as occurrences.

        The series' observed dates, interval and count are recomputed from its whole history.
        A transaction under another merchant key has that key recorded as an alias, as a merge
        does, so a later detection pass groups it with this series rather than dropping the link
        — unless a series or alias already answers for the key, which keeps it.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
            SeriesTransactionsInvalidError: a transaction is unknown, another user's, or an
                inflow.
            TransactionAlreadyLinkedError: a transaction already belongs to a series.
        """
        series = self.get(user_id, series_id)
        selected = self._selected_transactions(user_id, None, transaction_ids)
        history = [transaction for _, transaction in self._repository.list_occurrences(series.id)]
        everything = sorted([*history, *selected], key=lambda t: (t.booked_date, t.id))

        identity = SeriesIdentity.for_user(self._repository, user_id)
        own = (series.account_id, series.merchant_key)
        aliases = [
            side
            for side in dict.fromkeys(
                (transaction.account_id, merchant_key(transaction)) for transaction in selected
            )
            if side != own and not identity.answers_for(side)
        ]
        _seed_observations(series, series.cadence, everything)
        attached = self._repository.attach(
            series, [transaction.id for transaction in selected], aliases
        )
        return self.present(user_id, [attached])[0]

    def candidates(
        self, user_id: str, series_id: str, *, q: str | None, page: int, page_size: int
    ) -> TransactionPage:
        """Outflows that could be added to a series, closest first, one page at a time.

        Every outflow of the user's that no series holds yet, on any account, since a series
        may already span accounts and `attach` accepts any of them. Card settlements are left
        out, as detection leaves them out. Ranked by closeness so the charge the user is looking
        for is near the top without a search: first those whose merchant key is the series' own
        or one merged into it, then the same key on another account or one `similarity` would call
        the same merchant, then the rest; within each, an amount close to the expected one first;
        then the most recent.

        Args:
            q: keeps only the outflows whose label or merchant contains it, ignoring case and
                accents (``cafe`` finds « Café »).
            page: 1-based.

        Returns:
            The page, with how many outflows match in all.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
        """
        series = self.get(user_id, series_id)
        own = (series.account_id, series.merchant_key)
        identity = SeriesIdentity.for_user(self._repository, user_id)

        def rank(transaction: Transaction) -> tuple[int, int, int, str]:
            key = merchant_key(transaction)
            if identity.side(transaction) == own:
                kinship = 0
            elif key == series.merchant_key or keys_alike(series.merchant_key, key):
                kinship = 1
            else:
                kinship = 2
            close = amounts_close(series.expected_amount_minor, transaction.amount_minor)
            return (
                kinship,
                0 if close else 1,
                -transaction.booked_date.toordinal(),
                transaction.id,
            )

        # The rank reads the merchant key, which only Python derives, so SQL narrows the rows
        # and the text match, the ordering and the page happen here. The match stays in Python
        # too: SQLite's LIKE folds ASCII case only, and the search must ignore accents.
        needle = _folded(q.strip()) if q else ""
        matches = sorted(
            (
                transaction
                for transaction in self._repository.list_unlinked_outflows_for_user(user_id)
                if not needle or needle in _searchable(transaction)
            ),
            key=rank,
        )
        start = (page - 1) * page_size
        return TransactionPage(
            items=self._presenter(user_id).transactions(matches[start : start + page_size]),
            page=page,
            page_size=page_size,
            total=len(matches),
        )

    def _selected_transactions(
        self, user_id: str, account_id: str | None, transaction_ids: list[str]
    ) -> list[Transaction]:
        """The transactions to link to a series, oldest first, checked one by one.

        ``account_id`` confines them to one account; `None` accepts any of the user's, since
        an existing series may already span accounts through a merge.

        Raises:
            SeriesTransactionsInvalidError: an id is unknown, another user's, outside
                ``account_id``, or an inflow.
            TransactionAlreadyLinkedError: one of them already belongs to a series.
        """
        wanted = list(dict.fromkeys(transaction_ids))
        if not wanted:
            return []
        by_id = {
            transaction.id: transaction
            for transaction in self._transactions.get_many_for_user(
                user_id, wanted, account_id=account_id
            )
        }
        invalid = [
            transaction_id
            for transaction_id in wanted
            if transaction_id not in by_id or by_id[transaction_id].amount_minor >= 0
        ]
        if invalid:
            raise SeriesTransactionsInvalidError(
                "These transactions cannot be linked to this series.",
                details={"transaction_ids": invalid},
            )
        linked = self._repository.linked_transaction_ids(wanted)
        if linked:
            raise TransactionAlreadyLinkedError(
                "Some of these transactions already belong to a series.",
                details={"transaction_ids": sorted(linked)},
            )
        return sorted((by_id[i] for i in wanted), key=lambda t: (t.booked_date, t.id))

    def update(self, user_id: str, series_id: str, data: SeriesUpdate) -> SeriesRead:
        """Patch a series' user-owned fields, validating a status change against the lifecycle.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
            CategoryInvalidError: `category_id` is set and is not one the caller may assign.
            InvalidSeriesTransitionError: the requested status is not reachable from the
                current one.
        """
        series = self.get(user_id, series_id)
        if data.category_id is not None:
            require_assignable(self._categories, user_id, data.category_id)
        # Checked before anything is assigned, so a rejected transition leaves the whole patch
        # unapplied rather than half of it.
        if data.status is not None:
            _check_transition(series.status, data.status)
            series.status = data.status
        if data.label is not None:
            series.label = data.label
        if data.category_id is not None:
            series.category_id = data.category_id
        # Only a real change pins the value: the series form resends both on every save.
        if data.cadence is not None and data.cadence != series.cadence:
            series.cadence = data.cadence
            series.cadence_set_by_user = True
            # A median from another band (or irregular's 0) would date the next charge on the old
            # rhythm; one that fits the new cadence is a measurement and stays.
            if data.cadence != "irregular" and (
                classify_cadence(series.median_interval_days) != data.cadence
            ):
                series.median_interval_days = NOMINAL_INTERVAL_DAYS[data.cadence]
                series.next_expected_date = series.last_seen_date + timedelta(
                    days=series.median_interval_days
                )
        if (
            data.expected_amount_minor is not None
            and data.expected_amount_minor != series.expected_amount_minor
        ):
            series.expected_amount_minor = data.expected_amount_minor
            series.amount_set_by_user = True
        # Hands the value back to detection; its next pass writes the detected one.
        if data.amount_set_by_user is False:
            series.amount_set_by_user = False
        if data.cadence_set_by_user is False:
            series.cadence_set_by_user = False
        return self.present(user_id, [self._repository.save(series)])[0]

    def delete(self, user_id: str, series_id: str) -> None:
        """Remove a declared series; dismiss a detected one.

        A manual series is pure user data, so deleting it deletes it. A detected one is a
        conclusion the ledger still supports: hard-deleting it would only invite the next
        detection pass to recreate it, so the delete is recorded as `dismissed` — the one place
        the user's "no" can live where detection will respect it.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
        """
        series = self.get(user_id, series_id)
        if series.is_manual:
            self._repository.delete(series)
            return
        series.status = "dismissed"
        self._repository.save(series)

    def set_archived(self, user_id: str, series_id: str, archived: bool) -> SeriesRead:
        """Archive a series, or restore one, as accounts and goals are archived.

        Nothing else changes: the status, the occurrences and the merchant key stay, so a
        restored series is exactly the one that was put away. Idempotent.

        Raises:
            SeriesNotFoundError: no such series, or it belongs to another user.
        """
        series = self.get(user_id, series_id)
        series.archived = archived
        return self.present(user_id, [self._repository.save(series)])[0]

    def summary(self, user_id: str, currency: str, today: date) -> RecurringSummary:
        """The monthly burden, the counts, and the price-increase and missed-charge signals.

        Archived series count nowhere: the user put them away.

        Everything here is derived at read time and nothing is written: a missed charge stops
        being true the moment the charge lands, so persisting it would mean carrying a flag that
        is wrong between an import and the next detection pass.
        """
        view = self._active_view(user_id, today)
        active = view.series

        monthly_total = 0
        cadence_counts = dict.fromkeys(NOMINAL_INTERVAL_DAYS, 0)
        for row in active:
            cadence_counts[row.cadence] += 1
            monthly = monthly_equivalent_minor(row.expected_amount_minor, row.cadence)
            if monthly is not None:
                monthly_total += monthly

        return RecurringSummary(
            monthly_total_minor=monthly_total,
            active_count=len(active),
            cadence_counts=cadence_counts,
            next_charge=_next_charge(view, today),
            price_increases=_price_increases(active, today),
            missed=view.missed,
            currency=currency,
        )

    def upcoming(self, user_id: str, currency: str, today: date) -> UpcomingCharges:
        """The charges the active series still expect this month, and the missed ones.

        The same series and the same signals as `summary`: archived, dismissed and cancelled
        series count nowhere, and the price rise and missed charge follow its rules. A series is
        due on its next expected date and every interval after it that falls between ``today``
        and the last day of ``today``'s month, both included, so a weekly series is due several
        times. An overdue series is left to the missed list, and an irregular series has no
        expected date to fall there. Each charge shows the logo its series does.
        """
        view = self._active_view(user_id, today)
        active = view.series
        through = last_of_month(month_index(today))
        rises = {rise.series_id: rise.delta_minor for rise in _price_increases(active, today)}
        due = [
            (row, view.next_due[row.id] + timedelta(days=row.median_interval_days * step))
            for row in active
            if row.cadence != "irregular"
            and row.median_interval_days > 0
            and today <= view.next_due[row.id] <= through
            for step in range(
                (through - view.next_due[row.id]).days // row.median_interval_days + 1
            )
        ]
        due.sort(key=lambda pair: pair[1])
        by_id = {row.id: row for row in active}
        overdue = [(by_id[charge.series_id], charge) for charge in view.missed]

        charges = [
            UpcomingCharge(
                series_id=row.id,
                label=row.label,
                amount_minor=row.expected_amount_minor,
                due_on=due_on,
                price_increase_minor=rises.get(row.id),
            )
            for row, due_on in due
        ]
        missed = [
            UpcomingMissedCharge(
                series_id=row.id,
                label=row.label,
                amount_minor=row.expected_amount_minor,
                expected_on=charge.expected_on,
                days_late=charge.days_late,
            )
            for row, charge in overdue
        ]
        latest = self._latest_charges([*(row for row, _ in due), *(row for row, _ in overdue)])
        presenter = self._presenter(user_id)
        for read in [*charges, *missed]:
            presenter.attach_logo(read, latest.get(read.series_id))
        return UpcomingCharges(
            through=through,
            total_minor=sum(charge.amount_minor for charge in charges),
            charges=charges,
            missed=missed,
            currency=currency,
        )

    def _active_view(self, user_id: str, today: date) -> ActiveView:
        """The active series, when each is next due, and their missed charges, for one request.

        `next_expected_date` is only rewritten by a detection pass, so a charge imported since
        would leave its series due on a date already paid. A series whose ledger shows an outflow
        newer than `last_seen_date` is due one interval after that outflow instead; nothing is
        written. The ledger is matched on the same merchant key the detector groups by, so an
        imported charge counts on its own, and a charge under a label merged into the series too.
        """
        active = [
            row
            for row in self._repository.list_for_user(user_id, archived=False)
            if row.status in ACTIVE_STATUSES
        ]
        dated = [row for row in active if row.cadence != "irregular" and row.median_interval_days]
        newest_charge = (
            self._newest_charge_dates(user_id, SeriesIdentity.for_user(self._repository, user_id))
            if dated
            else {}
        )
        next_due = {row.id: row.next_expected_date for row in active}
        for row in dated:
            charged = newest_charge.get((row.account_id, row.merchant_key), row.last_seen_date)
            if charged > row.last_seen_date:
                next_due[row.id] = charged + timedelta(days=row.median_interval_days)
        active.sort(key=lambda row: next_due[row.id])
        return ActiveView(series=active, next_due=next_due, missed=_missed(active, next_due, today))

    def _newest_charge_dates(self, user_id: str, identity: SeriesIdentity) -> dict[Side, date]:
        """The most recent outflow per canonical `(account_id, merchant_key)` in the user's ledger.

        Outflows only, and keyed exactly as the detector groups, aliases followed, so "has this
        subscription been charged since we last looked" is answered by the same notion of "this
        subscription" — a charge under a label merged into the series clears it too.
        """
        newest: dict[Side, date] = {}
        # One row per distinct label, already reduced to its newest date: several labels can
        # share a key, so the max is finished here.
        for (
            account_id,
            merchant,
            description,
            booked,
        ) in self._transactions.newest_outflow_dates_by_label(user_id):
            key = identity.canonical((account_id, label_key(merchant, description)))
            previous = newest.get(key)
            if previous is None or booked > previous:
                newest[key] = booked
        return newest


def _searchable(transaction: Transaction) -> str:
    """The text a candidate search looks in, folded like the query."""
    parts = (transaction.description_clean, transaction.description_raw, transaction.merchant)
    return _folded(" ".join(part for part in parts if part))


def _folded(text: str) -> str:
    """``text`` with case and accents set aside, so « CAFÉ », « café » and « cafe » meet."""
    decomposed = unicodedata.normalize("NFKD", text)
    return "".join(c for c in decomposed if not unicodedata.combining(c)).casefold()


def _with_seed(matches: list[Transaction], seed: Transaction) -> list[Transaction]:
    """``matches`` with ``seed`` in it, oldest first.

    A card settlement is left out of the matches, but one the user insists on is still the
    transaction they asked about.
    """
    if any(match.id == seed.id for match in matches):
        return matches
    return sorted([*matches, seed], key=lambda t: (t.booked_date, t.id))


def _matches(seed: Transaction, seed_key: str, transaction: Transaction, key: str) -> bool:
    """Whether ``transaction`` belongs in the preview started from ``seed``."""
    if key == seed_key:
        return True
    return keys_alike(seed_key, key) and amounts_close(seed.amount_minor, transaction.amount_minor)


def _keys_for(
    account_id: str, selected: list[Transaction], identity: SeriesIdentity
) -> tuple[str, list[str]]:
    """The key a series built from ``selected`` is tracked under, and the keys merged into it.

    The most frequent key wins, the newest charge's on a tie. The others become aliases, as a
    merge records them, so detection groups those charges with this series too, unless a
    series or alias already answers for one, which keeps it.
    """
    keys = [merchant_key(transaction) for transaction in selected]
    counts = Counter(keys)
    newest = {key: index for index, key in enumerate(keys)}
    main = max(counts, key=lambda key: (counts[key], newest[key]))
    aliases = [key for key in counts if key != main and not identity.answers_for((account_id, key))]
    return main, aliases


def _seed_observations(series: RecurringSeries, cadence: str, selected: list[Transaction]) -> None:
    """Fill the observed columns of a series from its charges, ``selected`` oldest first.

    The interval is the charges' median gap, or the cadence's nominal length when one charge
    has no gap to measure or the cadence is `irregular`.
    """
    interval = NOMINAL_INTERVAL_DAYS[cadence]
    first, last = selected[0].booked_date, selected[-1].booked_date
    gaps = [(b.booked_date - a.booked_date).days for a, b in pairwise(selected)]
    if gaps and cadence != "irregular":
        interval = median_low(gaps)
    series.median_interval_days = interval
    series.first_seen_date = first
    series.last_seen_date = last
    series.next_expected_date = last + timedelta(days=interval)
    series.occurrence_count = len(selected)


def _check_transition(current: str, requested: str) -> None:
    """Guard a status change against `LEGAL_TRANSITIONS`.

    Raises:
        InvalidSeriesTransitionError: the transition is not one the lifecycle allows.
    """
    if requested not in LEGAL_TRANSITIONS[current]:
        raise InvalidSeriesTransitionError(
            "That status change is not allowed for this series.",
            details={"from": current, "to": requested},
        )


def _missed(
    active: list[RecurringSeries], next_due: dict[str, date], today: date
) -> list[MissedCharge]:
    """Which active series are overdue past their tolerance.

    ``next_due`` already moved past any charge the ledger shows since the last detection pass,
    so a late charge imported this morning clears the signal without a new pass.
    """
    return [
        MissedCharge(
            series_id=row.id,
            expected_on=next_due[row.id],
            days_late=(today - next_due[row.id]).days,
        )
        for row in active
        if row.cadence != "irregular"
        and (today - next_due[row.id]).days > missed_tolerance_days(row.median_interval_days)
    ]


def _next_charge(view: ActiveView, today: date) -> NextCharge | None:
    """The soonest charge still ahead, or `None` when no active series expects one.

    The view's series arrive ordered by their next due date, so the first series that expects a
    charge at all is the answer — but only among the dates that have not passed. A series whose
    charge was due last week is late, not next: the panel prints it as a missed charge on its
    own row, and calling it « Prochain prélèvement » would put a date in the past on a card
    whose whole job is to say what is coming.
    """
    for row in view.series:
        due_on = view.next_due[row.id]
        if row.cadence == "irregular" or due_on < today:
            continue
        return NextCharge(
            series_id=row.id,
            label=row.label,
            amount_minor=row.expected_amount_minor,
            due_on=due_on,
        )
    return None


def _price_increases(active: list[RecurringSeries], today: date) -> list[PriceIncrease]:
    """Recent price *rises*, newest first.

    Filtered to rises because a subscription that got cheaper is not something to flag, and on
    an outflow a rise is the step growing more negative. The detector wrote both the delta and
    its date; this only decides what is still recent enough to be worth showing.
    """
    window_start = today - timedelta(days=PRICE_INCREASE_WINDOW_DAYS)
    increases = [
        PriceIncrease(
            series_id=row.id,
            delta_minor=row.price_change_minor,
            changed_at=row.price_changed_at,
        )
        for row in active
        if row.price_change_minor is not None
        and row.price_change_minor < 0
        and row.price_changed_at is not None
        and row.price_changed_at >= window_start
    ]
    return sorted(increases, key=lambda increase: increase.changed_at, reverse=True)
