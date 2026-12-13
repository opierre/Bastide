"""Data access for `Transaction` rows. The only place that queries this table."""

from collections.abc import Sequence
from datetime import date

from sqlalchemy import Row, Select, func, or_, select
from sqlalchemy.orm import Session, selectinload

from app.features.accounts.linked_cards import in_account
from app.features.accounts.models import Account
from app.features.categories.models import Category
from app.features.recurring.models import RecurringOccurrence
from app.features.transactions.models import Transaction


class TransactionRepository:
    """Queries and writes for transactions, always scoped to a user via the owning account."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def list_for_user(
        self,
        user_id: str,
        *,
        account_id: str | None,
        date_from: date | None,
        date_to: date | None,
        category_id: str | None,
        needs_review: bool | None,
        q: str | None,
        page: int,
        page_size: int,
        include_linked_cards: bool = False,
        import_batch_id: str | None = None,
        series_id: str | None = None,
    ) -> tuple[list[Transaction], int, int]:
        """Filtered, paginated transactions for a user, newest first, with the count and the net.

        With `include_linked_cards`, an `account_id` filter also takes in the rows of the
        deferred cards settled on that account (not archived), so the account reads with the
        card purchases its monthly debit pays.

        A `category_id` filter also takes in the rows filed under that category's
        sub-categories, so picking a main category shows everything beneath it.

        An `import_batch_id` filter keeps the rows that import added. A batch of another
        user matches nothing, since the account join already scopes rows to `user_id`.
        A `series_id` filter keeps the occurrences of that recurring series, scoped the same way.

        The net is the signed sum of every row the filters match, across all pages.

        Eager-loads `category` (`selectinload`) so rendering a page never triggers one query
        per row.
        """
        query = self._filtered(
            user_id,
            account_id=account_id,
            date_from=date_from,
            date_to=date_to,
            category_id=category_id,
            needs_review=needs_review,
            q=q,
            include_linked_cards=include_linked_cards,
            import_batch_id=import_batch_id,
            series_id=series_id,
        )

        matched = query.subquery()
        total, net = self._db.execute(
            select(func.count(), func.coalesce(func.sum(matched.c.amount_minor), 0))
        ).one()

        rows = list(
            self._db.scalars(
                query.options(selectinload(Transaction.category))
                .order_by(Transaction.booked_date.desc(), Transaction.id.desc())
                .offset((page - 1) * page_size)
                .limit(page_size)
            )
        )
        return rows, total, net

    def _filtered(
        self,
        user_id: str,
        *,
        account_id: str | None,
        date_from: date | None,
        date_to: date | None,
        category_id: str | None,
        needs_review: bool | None,
        q: str | None,
        include_linked_cards: bool,
        import_batch_id: str | None,
        series_id: str | None,
    ) -> Select[tuple[Transaction]]:
        """The user's transactions narrowed by the list's filters, unordered and unpaged."""
        query = (
            select(Transaction)
            .join(Account, Account.id == Transaction.account_id)
            .where(Account.user_id == user_id)
        )
        if account_id is not None:
            query = query.where(
                in_account(user_id, account_id, include_linked_cards=include_linked_cards)
            )
        if date_from is not None:
            query = query.where(Transaction.booked_date >= date_from)
        if date_to is not None:
            query = query.where(Transaction.booked_date <= date_to)
        if category_id is not None:
            subcategory_ids = select(Category.id).where(Category.parent_id == category_id)
            query = query.where(
                or_(
                    Transaction.category_id == category_id,
                    Transaction.category_id.in_(subcategory_ids),
                )
            )
        if needs_review is not None:
            query = query.where(Transaction.needs_review == needs_review)
        if import_batch_id is not None:
            query = query.where(Transaction.import_batch_id == import_batch_id)
        if series_id is not None:
            occurrences = select(RecurringOccurrence.transaction_id).where(
                RecurringOccurrence.series_id == series_id
            )
            query = query.where(Transaction.id.in_(occurrences))
        if q:
            pattern = f"%{q}%"
            query = query.where(
                or_(
                    Transaction.description_clean.ilike(pattern),
                    Transaction.merchant.ilike(pattern),
                )
            )
        return query

    def list_same_merchant_for_user(
        self, user_id: str, transaction: Transaction, *, limit: int
    ) -> list[Transaction]:
        """Up to `limit` earlier operations of the same merchant as `transaction`, newest first.

        The same merchant is the same `merchant`, case aside; a row without one is matched on
        its cleaned label instead. Any of the user's accounts; `transaction` itself is left out,
        and so is anything booked after it.
        """
        if transaction.merchant:
            same = func.lower(Transaction.merchant) == transaction.merchant.lower()
        else:
            same = Transaction.description_clean == transaction.description_clean
        return list(
            self._db.scalars(
                select(Transaction)
                .join(Account, Account.id == Transaction.account_id)
                .where(
                    Account.user_id == user_id,
                    Transaction.id != transaction.id,
                    Transaction.booked_date <= transaction.booked_date,
                    same,
                )
                .order_by(Transaction.booked_date.desc(), Transaction.id.desc())
                .limit(limit)
            )
        )

    def list_uncategorized_for_user(self, user_id: str) -> list[Transaction]:
        """The user's transactions carrying no category, newest first.

        The population a rule pack preview measures itself against: rows nothing has managed to
        categorise yet are exactly the ones a new pack could help with.
        """
        return list(
            self._db.scalars(
                select(Transaction)
                .join(Account, Account.id == Transaction.account_id)
                .where(Account.user_id == user_id, Transaction.category_id.is_(None))
                .order_by(Transaction.booked_date.desc(), Transaction.id.desc())
            )
        )

    def list_all_for_user(
        self, user_id: str, *, account_id: str | None = None
    ) -> list[Transaction]:
        """The user's whole history, oldest first, optionally narrowed to one account.

        Deliberately unpaginated and unfiltered: the recurring detector re-reads every row
        rather than only the new ones, because a third occurrence promotes a group that has
        been sitting below the threshold since long before this import.
        The scan is one pass over an account's rows at a scale of thousands. Detection is its
        only caller; every other read asks for the rows it needs.

        Eager-loads `category` (`selectinload`): detection reads it on every row to leave card
        settlements out, which would otherwise cost one query per row.
        """
        query = (
            select(Transaction)
            .join(Account, Account.id == Transaction.account_id)
            .where(Account.user_id == user_id)
            .options(selectinload(Transaction.category))
        )
        if account_id is not None:
            query = query.where(Transaction.account_id == account_id)
        return list(self._db.scalars(query.order_by(Transaction.booked_date, Transaction.id)))

    def get_many_for_user(
        self, user_id: str, transaction_ids: Sequence[str], *, account_id: str | None = None
    ) -> list[Transaction]:
        """Those of `transaction_ids` that are the user's, optionally only on one account.

        An unknown id, or another user's, is simply absent from the result, in no set order.
        """
        if not transaction_ids:
            return []
        query = (
            select(Transaction)
            .join(Account, Account.id == Transaction.account_id)
            .where(Account.user_id == user_id, Transaction.id.in_(transaction_ids))
            .options(selectinload(Transaction.category))
        )
        if account_id is not None:
            query = query.where(Transaction.account_id == account_id)
        return list(self._db.scalars(query))

    def newest_outflow_dates_by_label(
        self, user_id: str
    ) -> list[Row[tuple[str, str | None, str, date]]]:
        """The most recent outflow date per `(account_id, merchant, description_clean)`.

        A grouped `MAX(booked_date)`: one row per distinct label rather than one per charge,
        for a caller that groups labels further under keys of its own.
        """
        return list(
            self._db.execute(
                select(
                    Transaction.account_id,
                    Transaction.merchant,
                    Transaction.description_clean,
                    func.max(Transaction.booked_date),
                )
                .join(Account, Account.id == Transaction.account_id)
                .where(Account.user_id == user_id, Transaction.amount_minor < 0)
                .group_by(
                    Transaction.account_id, Transaction.merchant, Transaction.description_clean
                )
            )
        )

    def get_by_id_for_user(self, transaction_id: str, user_id: str) -> Transaction | None:
        return self._db.scalar(
            select(Transaction)
            .join(Account, Account.id == Transaction.account_id)
            .where(Transaction.id == transaction_id, Account.user_id == user_id)
            .options(selectinload(Transaction.category))
        )

    def update(self, transaction: Transaction) -> Transaction:
        self._db.commit()
        self._db.refresh(transaction)
        return transaction
