"""What a user's deferred cards have settled, and what they still owe — for many cards at once.

A card's settlements are the debits on the account that pays it which its enabled rule filed —
the rows whose `rule_id` names the rule, not those its pattern matches today: a row the rule
filed before its pattern was edited stays a settlement, and a row filed by hand never is. The
account overview (the paying account's linked cards, a card's own cycles) and the settlement
status (which cards don't yet count exactly once) both read them from here, so the two never
disagree on which rows settle a card.

Built for a batch of cards: one query loads every card's rule, one their settlements and one
the latest booking date of each paying account — never a paying account's whole ledger.
"""

from collections.abc import Iterable, Sequence
from dataclasses import dataclass
from datetime import date, timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.features.accounts.models import Account
from app.features.accounts.schemas import CardSettlementIssue
from app.features.rules.models import CategorizationRule
from app.features.transactions.models import Transaction

#: How long a card purchase may wait for its settlement before it reads as missed. A cycle runs
#: about a month and its debit lands within days of the close, wherever in the month the bank
#: closes it — so a purchase this old, with the paying account imported past it, was paid by a
#: debit the card's rule didn't match.
SETTLEMENT_OVERDUE = timedelta(days=45)


@dataclass(frozen=True)
class SettledCard:
    """One card's settlement facts, as read from the account that pays it."""

    card: Account
    #: The card's settlement rule, enabled or not; `None` while it has none.
    rule: CategorizationRule | None
    #: The rows on the paying account the enabled rule filed, oldest first.
    settlements: list[Transaction]
    #: The latest booking date on the paying account; `None` when it wasn't read or is empty.
    paying_latest: date | None

    @property
    def last_settlement(self) -> date | None:
        """The date of the card's latest settlement, if any."""
        return self.settlements[-1].booked_date if self.settlements else None


class CardSettlements:
    """The settlement facts of a batch of cards, read once on construction."""

    def __init__(self, db: Session, cards: Iterable[Account]) -> None:
        self._db = db
        self._cards = self._load(list(cards))

    @classmethod
    def for_user(cls, db: Session, user_id: str) -> CardSettlements:
        """Every open deferred card of the user's, oldest first."""
        cards = db.scalars(
            select(Account)
            .where(
                Account.user_id == user_id,
                Account.type == "deferred_card",
                Account.archived.is_(False),
            )
            .order_by(Account.created_at)
        )
        return cls(db, cards)

    @property
    def cards(self) -> Sequence[SettledCard]:
        """The batch's cards, in the order they were given."""
        return list(self._cards.values())

    def __getitem__(self, card_id: str) -> SettledCard:
        return self._cards[card_id]

    def open_cycle(self, card_id: str, today: date) -> int:
        """What the card's open cycle holds: its rows since its last settlement.

        With no settlement known, the rows since the first of the month — the page labels the
        figure "this month so far", which is what it then is.
        """
        last = self._cards[card_id].last_settlement
        start_after = last if last is not None else today.replace(day=1) - timedelta(days=1)
        total = self._db.scalar(
            select(func.sum(Transaction.amount_minor)).where(
                Transaction.account_id == card_id, Transaction.booked_date > start_after
            )
        )
        return total or 0

    def issue(self, card_id: str) -> CardSettlementIssue | None:
        """Why the card doesn't yet count exactly once, or `None` when it does.

        In order of what the user must do: name the account the card is paid from, save the
        card's rule, and — once both are in place — notice when the rule stopped matching: the
        card has purchases since its last settlement older than `SETTLEMENT_OVERDUE`, counted
        from the latest row of its paying account.
        """
        settled = self._cards[card_id]
        if settled.card.settlement_account_id is None:
            return CardSettlementIssue(account_id=card_id, issue="no_settlement_account")
        if settled.rule is None or not settled.rule.enabled:
            return CardSettlementIssue(account_id=card_id, issue="no_rule")
        unsettled = self._unsettled_purchases(settled)
        if not unsettled:
            return None
        return CardSettlementIssue(
            account_id=card_id,
            issue="unsettled",
            amount_minor=sum(row.amount_minor for row in unsettled),
            count=len(unsettled),
            since=unsettled[0].booked_date,
        )

    def issues(self) -> list[CardSettlementIssue]:
        """The issue of every card in the batch that has one, in the batch's order."""
        return [issue for card_id in self._cards if (issue := self.issue(card_id)) is not None]

    def _load(self, cards: list[Account]) -> dict[str, SettledCard]:
        """Each card's rule, their settlements and each paying account's latest date: 3 queries."""
        if not cards:
            return {}
        rules = {
            rule.settlement_card_id: rule
            for rule in self._db.scalars(
                select(CategorizationRule).where(
                    CategorizationRule.settlement_card_id.in_([card.id for card in cards])
                )
            )
        }
        loaded: dict[str, SettledCard] = {}
        by_paying: dict[str, list[Account]] = {}
        for card in cards:
            rule = rules.get(card.id)
            loaded[card.id] = SettledCard(card=card, rule=rule, settlements=[], paying_latest=None)
            if rule is not None and rule.enabled and card.settlement_account_id is not None:
                by_paying.setdefault(card.settlement_account_id, []).append(card)

        if not by_paying:
            return loaded
        latest: dict[str, date] = {
            account_id: booked
            for account_id, booked in self._db.execute(
                select(Transaction.account_id, func.max(Transaction.booked_date))
                .where(Transaction.account_id.in_(by_paying))
                .group_by(Transaction.account_id)
            ).tuples()
        }
        filed: dict[str, list[Transaction]] = {}
        paid = [card for cards_paid in by_paying.values() for card in cards_paid]
        for row in self._db.scalars(
            select(Transaction)
            .where(
                Transaction.rule_id.in_([rules[card.id].id for card in paid]),
                Transaction.account_id.in_(by_paying),
            )
            .order_by(Transaction.booked_date)
        ):
            filed.setdefault(row.rule_id or "", []).append(row)
        for card in paid:
            rule = rules[card.id]
            loaded[card.id] = SettledCard(
                card=card,
                rule=rule,
                settlements=[
                    row
                    for row in filed.get(rule.id, [])
                    if row.account_id == card.settlement_account_id
                ],
                paying_latest=latest.get(card.settlement_account_id or ""),
            )
        return loaded

    def _unsettled_purchases(self, settled: SettledCard) -> list[Transaction]:
        """The card's purchases after its last settlement, overdue against its paying account."""
        if settled.paying_latest is None:
            return []
        query = (
            select(Transaction)
            .where(
                Transaction.account_id == settled.card.id,
                Transaction.amount_minor < 0,
                Transaction.booked_date <= settled.paying_latest - SETTLEMENT_OVERDUE,
            )
            .order_by(Transaction.booked_date)
        )
        last = settled.last_settlement
        if last is not None:
            query = query.where(Transaction.booked_date > last)
        return list(self._db.scalars(query))
