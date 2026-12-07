"""Turning transactions and series into their API models, with their logos already attached.

Every response that shows a merchant chip goes through here, so a service cannot hand out a
`TransactionRead` or a `SeriesRead` that forgot its logo, nor a `TransactionRead` that forgot
its recurring series: the presenter is the only place that builds one from a row.
"""

from collections.abc import Iterable, Mapping, Sequence

from app.features.recurring.models import RecurringSeries
from app.features.recurring.schemas import SeriesRead
from app.features.rules.engine import RuleSubject
from app.features.rules.logos import LogoCarrier, RuleLogoResolver
from app.features.rules.repository import RuleRepository
from app.features.transactions.models import Transaction
from app.features.transactions.repository import TransactionRepository
from app.features.transactions.schemas import TransactionRead


class ReadPresenter:
    """Builds one user's read models. Their rules are loaded once, on the first logo asked for.

    Made per call, so the rule cache never outlives the request that filled it.
    """

    def __init__(self, resolver: RuleLogoResolver, transactions: TransactionRepository) -> None:
        self._resolver = resolver
        self._transactions = transactions

    @classmethod
    def for_user(
        cls, rules: RuleRepository, transactions: TransactionRepository, user_id: str
    ) -> ReadPresenter:
        """The presenter for ``user_id``'s rows, resolving logos from their rules."""
        return cls(RuleLogoResolver(rules, user_id), transactions)

    def transaction(self, transaction: Transaction) -> TransactionRead:
        """A transaction as the API returns it, with its series and the logo of its rule."""
        return self.transactions([transaction])[0]

    def transactions(self, transactions: Iterable[Transaction]) -> list[TransactionRead]:
        """Each transaction as the API returns it, in the same order.

        The series ids of the whole batch are looked up at once rather than row by row.
        """
        reads = [TransactionRead.model_validate(transaction) for transaction in transactions]
        series_ids = self._transactions.series_ids([read.id for read in reads])
        for read in reads:
            read.recurring_series_id = series_ids.get(read.id)
            self._resolver.fill(read, read)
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
            self._resolver.fill(read, latest.get(read.id))
        return reads

    def attach_logo(self, carrier: LogoCarrier, subject: RuleSubject | None) -> None:
        """Set the logo of a response built elsewhere (an upcoming charge) from ``subject``."""
        self._resolver.fill(carrier, subject)
