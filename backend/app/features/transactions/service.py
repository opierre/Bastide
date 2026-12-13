"""Business logic for listing, fetching, and patching transactions."""

from datetime import date

from sqlalchemy.orm import Session

from app.core.errors import NotFoundError, ValidationError
from app.features.categories.repository import CategoryRepository
from app.features.transactions.filing import file_by_user
from app.features.transactions.models import Transaction
from app.features.transactions.read_model import (
    ReadPresenter,
    TransactionContext,
    transaction_context,
)
from app.features.transactions.repository import TransactionRepository
from app.features.transactions.schemas import TransactionPage, TransactionRead, TransactionUpdate

PAGE_SIZE = 50

#: The largest page a client may ask for with `limit`.
MAX_PAGE_SIZE = 200


class TransactionNotFoundError(NotFoundError):
    """Raised when a transaction doesn't exist or doesn't belong to the caller."""

    code = "TRANSACTION_NOT_FOUND"


class TransactionLimitInvalidError(ValidationError):
    """Raised when a list asks for fewer than one or more than `MAX_PAGE_SIZE` rows."""

    code = "TRANSACTION_LIMIT_INVALID"


class TransactionService:
    """Transaction listing/detail (user-scoped) and the user category/description override."""

    def __init__(
        self,
        repository: TransactionRepository,
        categories: CategoryRepository,
        db: Session,
    ) -> None:
        self._repository = repository
        self._categories = categories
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
        include_linked_cards: bool = False,
        import_batch_id: str | None = None,
        series_id: str | None = None,
        limit: int = PAGE_SIZE,
    ) -> TransactionPage:
        """A filtered, paginated page of the user's transactions, the match count and the net.

        `limit` sets the page size, 1 to `MAX_PAGE_SIZE`. The net sums every matching row.

        `include_linked_cards` adds, to an account filter, the rows of the deferred cards
        settled on that account. `import_batch_id` keeps only the rows that import added,
        `series_id` only the occurrences of that recurring series.

        Raises:
            TransactionLimitInvalidError: `limit` is out of range.
        """
        if not 1 <= limit <= MAX_PAGE_SIZE:
            raise TransactionLimitInvalidError(f"limit must be between 1 and {MAX_PAGE_SIZE}")
        items, total, net = self._repository.list_for_user(
            user_id,
            account_id=account_id,
            date_from=date_from,
            date_to=date_to,
            category_id=category_id,
            needs_review=needs_review,
            q=q,
            page=max(page, 1),
            page_size=limit,
            include_linked_cards=include_linked_cards,
            import_batch_id=import_batch_id,
            series_id=series_id,
        )
        return TransactionPage(
            items=ReadPresenter.for_user(self._db, user_id).transactions(items),
            page=page,
            page_size=limit,
            total=total,
            net_minor=net,
        )

    def get(self, user_id: str, transaction_id: str) -> TransactionRead:
        """Fetch a single transaction the user owns (via its account).

        Raises:
            TransactionNotFoundError: no such transaction, or it belongs to another user.
        """
        transaction = self._get(user_id, transaction_id)
        return ReadPresenter.for_user(self._db, user_id).transaction(transaction)

    def _get(self, user_id: str, transaction_id: str) -> Transaction:
        transaction = self._repository.get_by_id_for_user(transaction_id, user_id)
        if transaction is None:
            raise TransactionNotFoundError("Transaction not found.")
        return transaction

    def update(self, user_id: str, transaction_id: str, data: TransactionUpdate) -> TransactionRead:
        """Patch category/description/merchant.

        A `category_id` edit is a user categorization (`filing.file_by_user`), which protects the
        row from future rule and model runs.

        Raises:
            TransactionNotFoundError: no such transaction, or it belongs to another user.
            CategoryInvalidError: no such category, or it is another user's.
        """
        transaction = self._get(user_id, transaction_id)
        if data.category_id is not None:
            file_by_user(
                transaction, data.category_id, user_id=user_id, categories=self._categories
            )
        if data.description_clean is not None:
            transaction.description_clean = data.description_clean
        if data.merchant is not None:
            transaction.merchant = data.merchant
        self._repository.update(transaction)
        return ReadPresenter.for_user(self._db, user_id).transaction(transaction)

    def context(self, user_id: str, transaction_id: str) -> TransactionContext:
        """What the inspector shows around a transaction the user owns.

        Raises:
            TransactionNotFoundError: no such transaction, or it belongs to another user.
        """
        return transaction_context(self._db, user_id, self._get(user_id, transaction_id))
