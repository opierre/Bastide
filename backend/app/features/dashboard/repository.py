"""Data access for the dashboard: monthly income/expense and category aggregation."""

from datetime import date
from typing import Any, cast

from sqlalchemy import ColumnElement, case, func, select
from sqlalchemy.orm import Session, aliased

from app.features.categories.hues import CategoryHue
from app.features.categories.models import Category
from app.features.settings.models import UserSettings
from app.features.transactions.ledger import (
    ANY_ACCOUNT,
    EXPENSE_BY_SIGN,
    INCOME_BY_SIGN,
    NOT_A_TRANSFER,
    bucket_key,
    ledger_rows,
    month_bucket,
)
from app.features.transactions.models import Transaction

# Bucket key for expense transactions with no category (`category_id IS NULL`). Mirrors the
# system category's i18n key so the frontend resolves it exactly like a real category would.
UNCATEGORIZED_KEY = "category.other.uncategorized"

# Hue slot of that bucket: the neutral catch-all, like any category without a hue.
UNCATEGORIZED_HUE: CategoryHue = "cat0"


class DashboardRepository:
    """Aggregates a user's transactions for the dashboard summary.

    Which rows count is picked from the named ledger filters: every account, archived ones
    included (`ANY_ACCOUNT`); every row but transfers (`NOT_A_TRANSFER`); income and expense by
    amount sign (`INCOME_BY_SIGN`, `EXPENSE_BY_SIGN`), so uncategorized rows count too.
    """

    def __init__(self, db: Session) -> None:
        self._db = db

    def savings_rate_goal_percent(self, user_id: str) -> int | None:
        """The user's savings-rate goal in whole percent; `None` with no settings row yet."""
        return self._db.scalar(
            select(UserSettings.savings_rate_goal_percent).where(UserSettings.user_id == user_id)
        )

    def monthly_totals_by_month(
        self, user_id: str, start: date, end: date
    ) -> dict[tuple[int, int], tuple[int, int]]:
        """`(year, month)` → `(income, expense)` for every month in `[start, end)` that has rows.

        Income sums the positive amounts and expense the magnitude of the negative ones, both in
        minor units, excluding transfers. Grouped per month so a summary and its comparison
        month, or a whole trend series, cost one query. Months with no transactions are simply
        absent from the mapping; the caller decides what a gap means (zero, so far).
        """
        year, month = month_bucket()
        income_expr = func.sum(case((INCOME_BY_SIGN, Transaction.amount_minor), else_=0))
        expense_expr = func.sum(case((EXPENSE_BY_SIGN, -Transaction.amount_minor), else_=0))
        rows = self._db.execute(
            ledger_rows(user_id, year, month, income_expr, expense_expr)
            .where(
                ANY_ACCOUNT,
                NOT_A_TRANSFER,
                Transaction.booked_date >= start,
                Transaction.booked_date < end,
            )
            .group_by(year, month)
        ).all()
        return {
            bucket_key(row_year, row_month): (income or 0, expense or 0)
            for row_year, row_month, income, expense in rows
        }

    def expense_breakdown(
        self, user_id: str, month_start: date, month_end: date
    ) -> list[tuple[str | None, str, CategoryHue, int]]:
        """`(category_id, name, hue, amount_minor)` per top-level category for the month's expenses.

        A subcategory's spending rolls up to its parent, so each row is a top-level category
        (categories are two levels deep: a parent is always top-level). `hue` is that top-level
        category's slot, so a custom category is drawn in the hue it picked. Transfers are
        excluded by the transaction's own category. Expense transactions with no category are
        grouped into a single `None`/`UNCATEGORIZED_KEY` bucket. `amount_minor` is the positive
        magnitude of the (negative) expense.
        """
        rows = self._expense_by_top_category(user_id, month_start, month_end, by_month=False)
        return [(category_id, name, hue, amount) for category_id, name, hue, _, amount in rows]

    def expense_by_category_and_month(
        self, user_id: str, start: date, end: date
    ) -> list[tuple[str | None, str, CategoryHue, tuple[int, int], int]]:
        """`(category_id, name, hue, (year, month), amount_minor)` for expenses in `[start, end)`.

        The same buckets as `expense_breakdown` (top-level categories with their subcategories,
        transfers excluded, one uncategorised bucket, positive magnitudes), split per month in
        one grouped query. A month without spending in a category is absent.
        """
        return self._expense_by_top_category(user_id, start, end, by_month=True)

    def first_booked_date(self, user_id: str) -> date | None:
        """The booking date of the user's earliest transaction, any kind; `None` with none."""
        return self._db.scalar(
            ledger_rows(user_id, func.min(Transaction.booked_date)).where(ANY_ACCOUNT)
        )

    def last_booked_date(self, user_id: str) -> date | None:
        """The booking date of the user's latest transaction, any kind; `None` with none."""
        return self._db.scalar(
            ledger_rows(user_id, func.max(Transaction.booked_date)).where(ANY_ACCOUNT)
        )

    def _expense_by_top_category(
        self, user_id: str, start: date, end: date, *, by_month: bool
    ) -> list[tuple[str | None, str, CategoryHue, tuple[int, int], int]]:
        """Expense magnitudes per top-level category in `[start, end)`, optionally per month.

        Without `by_month` every row carries `(0, 0)` as its month.
        """
        parent = aliased(Category)
        top_id = func.coalesce(parent.id, Category.id)
        top_name = func.coalesce(parent.name, Category.name)
        top_color = func.coalesce(parent.color, Category.color)
        amount_expr = func.sum(-Transaction.amount_minor)
        group_columns: list[ColumnElement[Any]] = [top_id, top_name, top_color]
        if by_month:
            group_columns += month_bucket()
        rows = self._db.execute(
            ledger_rows(user_id, *group_columns, amount_expr)
            .outerjoin(parent, parent.id == Category.parent_id)
            .where(
                ANY_ACCOUNT,
                NOT_A_TRANSFER,
                EXPENSE_BY_SIGN,
                Transaction.booked_date >= start,
                Transaction.booked_date < end,
            )
            .group_by(*group_columns)
        ).all()
        result: list[tuple[str | None, str, CategoryHue, tuple[int, int], int]] = []
        for row in rows:
            category_id, name, color = row[0], row[1], row[2]
            month = bucket_key(row[3], row[4]) if by_month else (0, 0)
            amount = int(row[-1])
            if category_id is None:
                result.append((None, UNCATEGORIZED_KEY, UNCATEGORIZED_HUE, month, amount))
            else:
                result.append((category_id, name, cast(CategoryHue, color), month, amount))
        return result
