"""Which series a charge belongs to: the one place the merchant-alias rule lives.

A charge is keyed by its side, `(account_id, merchant_key)`. A merge records the merged-away
side as an alias of the series that absorbed it, possibly on another account, so the side a
charge answers to is its own unless an alias points it elsewhere. Every reader that asks "is
this charge that series'" — detection, the manual-series extension, the preview, the
candidates, the missed-charge check — asks it here, so a merge holds everywhere at once.
"""

from collections.abc import Iterable, Mapping
from typing import Self

from app.features.recurring.models import RecurringSeries
from app.features.recurring.normalize import merchant_key
from app.features.recurring.repository import RecurringRepository
from app.features.transactions.models import Transaction

type Side = tuple[str, str]


class SeriesIdentity:
    """A user's series sides and merchant aliases, read once per request."""

    def __init__(self, series: Iterable[RecurringSeries], aliases: Mapping[Side, Side]) -> None:
        self._owners = {(row.account_id, row.merchant_key): row.id for row in series}
        self._aliases = dict(aliases)

    @classmethod
    def for_user(cls, repository: RecurringRepository, user_id: str) -> Self:
        """Every series and alias of ``user_id``, archived and frozen series included."""
        return cls(repository.list_for_user(user_id), repository.aliases_for_user(user_id))

    def canonical(self, side: Side) -> Side:
        """The side ``side`` answers to once aliases are followed."""
        return self._aliases.get(side, side)

    def side(self, transaction: Transaction) -> Side:
        """The canonical side of ``transaction``."""
        return self.canonical((transaction.account_id, merchant_key(transaction)))

    def owner(self, transaction: Transaction) -> str | None:
        """The id of the series ``transaction`` belongs to by its key, or `None`."""
        return self._owners.get(self.side(transaction))

    def answers_for(self, side: Side) -> bool:
        """Whether a series or an alias already holds ``side``, so nothing else may claim it."""
        return side in self._owners or side in self._aliases

    def linked_accounts(self, account_id: str) -> set[str]:
        """``account_id`` and every account a chain of merges ties it to."""
        links = [(source[0], target[0]) for source, target in self._aliases.items()]
        scope = {account_id}
        grew = True
        while grew:
            grew = False
            for first, second in links:
                if (first in scope) != (second in scope):
                    scope.update((first, second))
                    grew = True
        return scope
