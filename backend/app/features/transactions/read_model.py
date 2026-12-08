"""The read model: transactions and series as the API returns them, and a transaction's context.

The one module that composes transactions with recurring, imports and rule logos, so none of
those features has to import another to build a response. It depends on them; none of them
depends back on it. Rules reach it only through `LogoFill`, a port: the presenter asks for a
logo and never sees a rule.

Every response that shows a merchant chip goes through `ReadPresenter`, so a service cannot
hand out a `TransactionRead` or a `SeriesRead` that forgot its logo, nor a `TransactionRead`
that forgot its recurring series: the presenter is the only place that builds one from a row.
"""

from collections.abc import Callable, Iterable, Mapping, Sequence
from dataclasses import dataclass

from sqlalchemy.orm import Session

from app.features.imports.repository import ImportRepository
from app.features.recurring.models import RecurringSeries
from app.features.recurring.repository import RecurringRepository
from app.features.recurring.schemas import SeriesRead
from app.features.rules.engine import RuleSubject, matches, prepare
from app.features.rules.logos import LogoCarrier, RuleLogoResolver
from app.features.rules.models import CategorizationRule
from app.features.rules.repository import RuleRepository
from app.features.transactions.models import Transaction
from app.features.transactions.repository import TransactionRepository
from app.features.transactions.schemas import TransactionRead

#: How many earlier operations of the same merchant the inspector lists.
SAME_MERCHANT_LIMIT = 5

#: The logo port: set a carrier's logo from the row a rule would read, none for no row.
LogoFill = Callable[[LogoCarrier, RuleSubject | None], None]


class ReadPresenter:
    """Builds one user's read models. Made per call, so the logo cache never outlives the
    request that filled it."""

    def __init__(self, logos: LogoFill, recurring: RecurringRepository) -> None:
        self._logos = logos
        self._recurring = recurring

    @classmethod
    def for_user(cls, db: Session, user_id: str) -> ReadPresenter:
        """The presenter for ``user_id``'s rows, resolving logos from their rules."""
        return cls(RuleLogoResolver(RuleRepository(db), user_id).fill, RecurringRepository(db))

    def transaction(self, transaction: Transaction) -> TransactionRead:
        """A transaction as the API returns it, with its series and the logo of its rule."""
        return self.transactions([transaction])[0]

    def transactions(self, transactions: Iterable[Transaction]) -> list[TransactionRead]:
        """Each transaction as the API returns it, in the same order.

        The series ids of the whole batch are looked up at once rather than row by row.
        """
        reads = [TransactionRead.model_validate(transaction) for transaction in transactions]
        series_ids = self._recurring.series_ids([read.id for read in reads])
        for read in reads:
            read.recurring_series_id = series_ids.get(read.id)
            self._logos(read, read)
        return reads

    def series(
        self, series: Sequence[RecurringSeries], latest: Mapping[str, RuleSubject]
    ) -> list[SeriesRead]:
        """Each series as the API returns it, in the same order.

        A series has no merchant of its own a rule could read, so it shows the logo its most
        recent charge would: ``latest`` maps a series id to that charge. A series with no
        charge shows none.
        """
        reads = [SeriesRead.model_validate(row) for row in series]
        for read in reads:
            self._logos(read, latest.get(read.id))
        return reads

    def attach_logo(self, carrier: LogoCarrier, subject: RuleSubject | None) -> None:
        """Set the logo of a response built elsewhere (an upcoming charge) from ``subject``."""
        self._logos(carrier, subject)


@dataclass(frozen=True)
class TransactionContext:
    """What surrounds a transaction: its import, the rule that filed it, its series, and the
    merchant's earlier operations."""

    import_batch_id: str
    import_file_name: str | None
    rule: CategorizationRule | None
    series: RecurringSeries | None
    same_merchant: list[Transaction]


def transaction_context(db: Session, user_id: str, transaction: Transaction) -> TransactionContext:
    """What the inspector shows around ``transaction``, which the caller checked is the user's.

    The rule is resolved when read, as the logo is: a transaction does not record which rule
    filed it. It is the first enabled rule, by priority, that matches the row and targets its
    category, and only for a row a rule filed.
    """
    recurring = RecurringRepository(db)
    series_id = recurring.series_ids([transaction.id]).get(transaction.id)
    return TransactionContext(
        import_batch_id=transaction.import_batch_id,
        import_file_name=ImportRepository(db).file_name(transaction.import_batch_id),
        rule=_filing_rule(RuleRepository(db), user_id, transaction),
        series=recurring.get_series(series_id) if series_id is not None else None,
        same_merchant=TransactionRepository(db).list_same_merchant_for_user(
            user_id, transaction, limit=SAME_MERCHANT_LIMIT
        ),
    )


def _filing_rule(
    rules: RuleRepository, user_id: str, transaction: Transaction
) -> CategorizationRule | None:
    if transaction.categorization_source != "rule" or transaction.category_id is None:
        return None
    for rule in prepare(rules.list_enabled_by_user(user_id)):
        if rule.category_id == transaction.category_id and matches(transaction, rule):
            return rule
    return None
