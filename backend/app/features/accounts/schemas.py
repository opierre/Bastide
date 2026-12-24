"""Request/response schemas for the accounts feature."""

from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, Field

from app.features.institutions.schemas import InstitutionName

# `deferred_card` is the holding account a deferred-debit card gets: French banks
# post card purchases to it during the month and settle the total against the
# current account on one date. It is a real balance the user watches, so it is an
# account type rather than a flag on `credit`.
AccountType = Literal["checking", "savings", "credit", "deferred_card", "cash", "other"]


class AccountCreate(BaseModel):
    """Payload to open a new account."""

    name: str = Field(min_length=1, max_length=255)
    type: AccountType
    institution: InstitutionName
    opening_balance_minor: int
    ofx_account_id: str | None = Field(
        default=None,
        max_length=255,
        description="The bank's own account id (OFX `ACCTID`). Optional, unique per user.",
    )
    currency: str | None = Field(
        default=None,
        min_length=3,
        max_length=3,
        pattern=r"^[A-Za-z]{3}$",
        description=(
            "ISO 4217 code the account is denominated in. Omit — the normal case — and it "
            "defaults to the user's. Sent only when the source *declares* one, i.e. an OFX "
            "statement's `CURDEF`: the file states which currency its figures are in, and "
            "the account holding them has to agree or every balance it shows is mislabelled."
        ),
    )
    settlement_account_id: str | None = Field(
        default=None,
        description=(
            "Deferred cards only, and required for one: the account the card's monthly debit "
            "is drawn from. Must be another of the user's accounts, not itself a card."
        ),
    )


class AccountUpdate(BaseModel):
    """Patch payload: name, type, institution, the bank's account id, and the opening
    balance are mutable.

    `ofx_account_id` is patchable so an account created before its first import can be
    bound to the id its statements carry. `opening_balance_minor` can be corrected
    only while no statement has declared a balance (`LEDGERBAL`): from then on it is worked out
    from the statements.
    """

    name: str | None = Field(default=None, min_length=1, max_length=255)
    type: AccountType | None = None
    institution: InstitutionName | None = None
    ofx_account_id: str | None = Field(default=None, max_length=255)
    opening_balance_minor: int | None = None
    settlement_account_id: str | None = Field(
        default=None,
        description=(
            "Deferred cards only: the account the card's monthly debit is drawn from, or "
            "null to clear it. Must be another of the user's accounts, not itself a card."
        ),
    )


class AccountRead(BaseModel):
    """An account as returned by the API, including its derived current balance."""

    id: str
    name: str
    type: str
    institution: str
    currency: str
    ofx_account_id: str | None
    settlement_account_id: str | None
    opening_balance_minor: int
    balance_minor: int
    balance_declared: bool = Field(
        description=(
            "Whether a statement has declared the account's balance; its opening balance is then "
            "worked out from the statements and cannot be edited."
        )
    )
    last_transaction_date: date | None = Field(
        description="Booking date of the account's latest transaction; null when it has none."
    )
    last_import_at: datetime | None = Field(
        description="When a statement last landed in the account; null before any import."
    )
    month_change_minor: int = Field(
        description="Net movement booked since the first of the current month, signed."
    )
    archived: bool
    created_at: datetime
    updated_at: datetime


SettlementMatchType = Literal["contains", "equals", "regex"]


class SettlementRuleRead(BaseModel):
    """A deferred card's settlement rule: what in a debit's label says it pays this card."""

    id: str
    match_type: str
    pattern: str
    enabled: bool
    applies_from: date | None


class SettlementRuleState(BaseModel):
    """A card's settlement rule, if it has one, and the pattern proposed for it."""

    rule: SettlementRuleRead | None
    suggested_pattern: str | None = Field(
        description=(
            "Read from the labels of the account that pays the card: the fragment naming the "
            "card that recurs month after month. Null when the card's number is unknown."
        )
    )
    suggested_applies_from: date | None = Field(
        description=(
            "The first debit, among those the rule's pattern (else the suggested one) matches, "
            "whose whole cycle the card's imported history covers: earlier debits pay purchases "
            "the ledger doesn't hold, and stay spending. Null when the card has no transaction."
        )
    )


class SettlementRuleWrite(BaseModel):
    """Create or replace a card's settlement rule. It matches the cleaned label."""

    match_type: SettlementMatchType = "contains"
    pattern: str = Field(min_length=1, max_length=255)
    applies_from: date | None = Field(
        default=None,
        description="Debits booked before this date are left to count as spending.",
    )


class SettlementRuleSaved(BaseModel):
    """The saved rule, and how many already-imported rows it filed as a settlement."""

    rule: SettlementRuleRead
    recategorized_count: int


CardSettlementIssueKind = Literal["no_settlement_account", "no_rule", "unsettled"]


class CardSettlementIssue(BaseModel):
    """What keeps one deferred card's purchases from counting exactly once.

    The first missing step only: a card with no settlement account is not also told it lacks
    a rule.
    """

    account_id: str
    issue: CardSettlementIssueKind
    #: `unsettled` only: the card's purchases since its last settlement that its paying account,
    #: imported well past them, shows no settlement for — the rule no longer matches the bank's
    #: wording, most likely. Their total, signed (negative), how many, and the oldest's date.
    amount_minor: int | None = None
    count: int | None = None
    since: date | None = None


class CardSettlementStatus(BaseModel):
    """Every deferred card that needs the user's attention; empty when all count once."""

    cards: list[CardSettlementIssue]


class BalancePoint(BaseModel):
    """An account's balance at one month's end — at today, for the current month."""

    as_of: date
    balance_minor: int


class PeriodStats(BaseModel):
    """How an account moved over the last twelve months.

    Every row booked after `since` counts, transfers included, so the two flows reconcile
    with the balance itself.
    """

    since: date = Field(description="The month-end the period starts after.")
    inflow_minor: int
    outflow_minor: int
    consecutive_rising_months: int = Field(
        description="How many month-ends in a row, up to today, closed above the one before."
    )


class MonthFlows(BaseModel):
    """What came in and went out of an account since the first of the current month.

    Every row booked on or after `since` counts, transfers included, like `PeriodStats`; the
    net is `inflow_minor + outflow_minor`.
    """

    since: date = Field(description="The first day of the current month.")
    inflow_minor: int
    outflow_minor: int


class LinkedCard(BaseModel):
    """A deferred card settled from the account, and what its current cycle holds so far."""

    id: str
    name: str
    institution: str
    card_last_digits: str | None
    cycle_amount_minor: int = Field(
        description=(
            "The card's rows since its last settlement — since the first of the month while no "
            "settlement is known. Signed: negative for spending."
        )
    )
    next_debit_date: date | None = Field(
        description="A month after the last settlement; null while none is known."
    )
    issue: CardSettlementIssueKind | None


class SettlementCycle(BaseModel):
    """One settlement cycle of a deferred card: a settled debit, or the open cycle."""

    settled_on: date | None = Field(description="The debit's date; null for the open cycle.")
    amount_minor: int


class CardSettlement(BaseModel):
    """A deferred card's settlement: who pays it, by which rule, and its cycles."""

    settlement_account_id: str | None
    rule: SettlementRuleRead | None
    cycles: list[SettlementCycle] = Field(
        description="Oldest first; the last one is always the open cycle."
    )
    next_debit_date: date | None


class AccountOverview(BaseModel):
    """Everything the account detail page shows beyond the transaction list."""

    account: AccountRead
    card_last_digits: str | None
    first_transaction_date: date | None
    last_import_at: datetime | None
    balance_history: list[BalancePoint] = Field(
        description=(
            "One point per month, oldest first, from the first transaction's month to today's; "
            "empty while the account has no transaction."
        )
    )
    period: PeriodStats
    month: MonthFlows
    linked_cards: list[LinkedCard]
    card_settlement: CardSettlement | None = Field(description="Deferred cards only.")
