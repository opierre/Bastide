"""Which ledger rows a total counts: the named filters every aggregate is built from.

Each rule is defined once here and named, so a feature that counts differently picks a
differently named filter instead of re-deriving the rule in its own query. The differences
between features are deliberate:

| Feature | Accounts | Transfers | Income |
|---|---|---|---|
| Dashboard | `ANY_ACCOUNT` (archived counted) | `NOT_A_TRANSFER` | `INCOME_BY_SIGN` |
| Mortgages debt ratio | `ACTIVE_ACCOUNT` | n/a | `INCOME_BY_CATEGORY` |
| Net worth | `COUNTS_TOWARD_NET_WORTH` | n/a | n/a |
| Recurring detection | n/a | `is_card_settlement` only | n/a |

"Is a transfer" and "is a card settlement" are two concepts. Every transfer-kind category
(savings, investments, card settlement...) is left out of the dashboard's flows, while recurring
detection leaves out the card settlement alone: a monthly savings transfer is still a recurring
series.

The SQL filters read `Transaction`, `Account` and `Category` columns, so the query must join
those tables: `ledger_rows` does, with the category outer-joined so uncategorized rows stay in.
"""

from typing import Any

from sqlalchemy import ColumnElement, Select, and_, extract, not_, or_, select, true

from app.features.accounts.models import Account
from app.features.categories.models import Category
from app.features.transactions.models import Transaction

#: The system category a deferred card's settlement is filed under (seeded in
#: `app/core/seed.py`).
CARD_SETTLEMENT_CATEGORY_KEY = "category.finance.card_settlement"

# --- accounts ---------------------------------------------------------------------------------

#: Every account of the user's, archived ones included: what was spent from an account the
#: user has since archived still happened in its month (dashboard).
ANY_ACCOUNT: ColumnElement[bool] = true()

#: Accounts the user has not archived (mortgages debt ratio).
ACTIVE_ACCOUNT: ColumnElement[bool] = Account.archived.is_(False)

#: Accounts whose balance is part of net worth: active ones, deferred cards left out. What a
#: card owes is settled by the account it is paid from, which already counts: counted too, a
#: month's card spending would leave net worth twice.
COUNTS_TOWARD_NET_WORTH: ColumnElement[bool] = and_(ACTIVE_ACCOUNT, Account.type != "deferred_card")

# --- transfers --------------------------------------------------------------------------------

#: A row filed under a transfer-kind category (savings, investments, card settlement...):
#: money moved between the user's own pockets, neither earned nor spent.
IS_TRANSFER: ColumnElement[bool] = Category.kind == "transfer"

#: Every row but transfers, uncategorized rows included (dashboard flows).
NOT_A_TRANSFER: ColumnElement[bool] = or_(Category.kind.is_(None), not_(IS_TRANSFER))

# --- income and spending ----------------------------------------------------------------------

#: Income by sign: every inflow, uncategorized rows included (dashboard).
INCOME_BY_SIGN: ColumnElement[bool] = Transaction.amount_minor > 0

#: Expense by sign: every outflow, uncategorized rows included (dashboard).
EXPENSE_BY_SIGN: ColumnElement[bool] = Transaction.amount_minor < 0

#: Income by category: rows filed under an income-kind category only, so a refund or an
#: uncategorized inflow does not inflate it (mortgages debt ratio).
INCOME_BY_CATEGORY: ColumnElement[bool] = Category.kind == "income"


def ledger_rows(user_id: str, *columns: Any) -> Select[Any]:
    """`SELECT columns` over the user's transactions, joined to their account and category.

    The category is outer-joined, so an uncategorized row stays in unless a filter needs a
    category. Add the named filters with `.where()`.
    """
    return (
        select(*columns)
        .select_from(Transaction)
        .join(Account, Account.id == Transaction.account_id)
        .outerjoin(Category, Category.id == Transaction.category_id)
        .where(Account.user_id == user_id)
    )


#: Every row but card settlements, uncategorized rows included (recurring, in SQL): the same
#: rule as `is_card_settlement`, for a query that filters before it loads.
NOT_A_CARD_SETTLEMENT: ColumnElement[bool] = or_(
    Category.name.is_(None), Category.name != CARD_SETTLEMENT_CATEGORY_KEY
)


def is_card_settlement(category: Category | None) -> bool:
    """Whether a row filed under ``category`` is a deferred-debit card's monthly settlement.

    Recognised by the category key the card's settlement rule files it under, not by the
    transfer kind it shares with savings and investments.
    """
    return category is not None and category.name == CARD_SETTLEMENT_CATEGORY_KEY


# --- month buckets ----------------------------------------------------------------------------


def month_bucket(
    day: ColumnElement[Any] | None = None,
) -> tuple[ColumnElement[Any], ColumnElement[Any]]:
    """The `(year, month)` columns to group rows by calendar month, booking date by default.

    `extract()` rather than `strftime()`, so the query keeps working on PostgreSQL: SQLAlchemy
    compiles it to each backend's own dialect. Read a row's values back with `bucket_key`.
    """
    column = Transaction.booked_date if day is None else day
    return extract("year", column), extract("month", column)


def bucket_key(year: Any, month: Any) -> tuple[int, int]:
    """The `(year, month)` integers of a row grouped by `month_bucket`.

    The database may return the extracted parts as floats or decimals; they are whole numbers.
    """
    return int(year), int(month)
