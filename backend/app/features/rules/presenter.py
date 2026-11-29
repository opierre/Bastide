"""Turning transactions and series into their API models, with their logos already attached.

Every response that shows a merchant chip goes through here, so a service cannot hand out a
`TransactionRead` or a `SeriesRead` that forgot its logo: the presenter is the only place that
builds one from a row.
"""

from collections.abc import Iterable, Mapping, Sequence

from app.features.recurring.models import RecurringSeries
from app.features.recurring.schemas import SeriesRead
from app.features.rules.engine import RuleSubject
from app.features.rules.logos import LogoCarrier, RuleLogoResolver
from app.features.rules.repository import RuleRepository
from app.features.transactions.models import Transaction
from app.features.transactions.schemas import TransactionRead


class ReadPresenter:
    """Builds one user's read models. Their rules are loaded once, on the first logo asked for.

    Made per call, so the rule cache never outlives the request that filled it.
    """

    def __init__(self, resolver: RuleLogoResolver) -> None:
        self._resolver = resolver

    @classmethod
    def for_user(cls, rules: RuleRepository, user_id: str) -> ReadPresenter:
        """The presenter for ``user_id``'s rows, resolving logos from their rules."""
        return cls(RuleLogoResolver(rules, user_id))

    def transaction(self, transaction: Transaction) -> TransactionRead:
        """A transaction as the API returns it, showing the logo of the rule it matches."""
        read = TransactionRead.model_validate(transaction)
        self._resolver.fill(read, read)
        return read

    def transactions(self, transactions: Iterable[Transaction]) -> list[TransactionRead]:
        """Each transaction as `transaction` presents it, in the same order."""
        return [self.transaction(transaction) for transaction in transactions]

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
