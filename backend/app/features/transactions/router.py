"""Transaction endpoints: user-scoped list with filters/search/pagination, detail, and patch."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.categories.repository import CategoryRepository
from app.features.transactions.repository import TransactionRepository
from app.features.transactions.schemas import (
    SameMerchantRead,
    TransactionContextRead,
    TransactionPage,
    TransactionRead,
    TransactionRuleRef,
    TransactionSeriesRef,
    TransactionUpdate,
)
from app.features.transactions.service import PAGE_SIZE, TransactionService

router = APIRouter(prefix="/api/v1/transactions", tags=["transactions"])


def _service(db: Annotated[Session, Depends(get_db)]) -> TransactionService:
    return TransactionService(
        TransactionRepository(db),
        CategoryRepository(db),
        db,
    )


@router.get("", response_model=TransactionPage)
async def list_transactions(
    service: Annotated[TransactionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    account_id: str | None = None,
    from_: Annotated[date | None, Query(alias="from")] = None,
    to: date | None = None,
    category_id: str | None = None,
    needs_review: bool | None = None,
    q: str | None = None,
    import_batch_id: str | None = None,
    series_id: str | None = None,
    page: Annotated[int, Query(ge=1)] = 1,
    include_linked_cards: bool = False,
    limit: int = PAGE_SIZE,
) -> TransactionPage:
    """List the caller's transactions, filtered, searched, and paginated.

    `include_linked_cards` widens an `account_id` filter to the deferred cards settled on that
    account. Each row keeps its own `account_id`, so a client can tell the card's apart.
    `category_id` matches that category and its sub-categories.
    `import_batch_id` keeps only the rows that import added.
    `series_id` keeps only the occurrences of that recurring series.
    `limit` sets the page size, 1 to 200 (default 50).
    `net_minor` sums every matching row across all pages.
    """
    return service.list_for_user(
        user.id,
        account_id=account_id,
        date_from=from_,
        date_to=to,
        category_id=category_id,
        needs_review=needs_review,
        q=q,
        import_batch_id=import_batch_id,
        series_id=series_id,
        page=page,
        include_linked_cards=include_linked_cards,
        limit=limit,
    )


@router.get("/{transaction_id}", response_model=TransactionRead)
async def get_transaction(
    transaction_id: str,
    service: Annotated[TransactionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> TransactionRead:
    """Fetch a single transaction the caller owns."""
    return service.get(user.id, transaction_id)


@router.patch("/{transaction_id}", response_model=TransactionRead)
async def update_transaction(
    transaction_id: str,
    payload: TransactionUpdate,
    service: Annotated[TransactionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> TransactionRead:
    """Patch category/description/merchant. A category edit sets `source=user`."""
    return service.update(user.id, transaction_id, payload)


@router.get("/{transaction_id}/context", response_model=TransactionContextRead)
async def get_transaction_context(
    transaction_id: str,
    service: Annotated[TransactionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> TransactionContextRead:
    """What the inspector shows around a transaction: its import's file name, the rule that
    filed it (rule-filed rows only), its recurring series, and up to five earlier operations of
    the same merchant (same `merchant`, or same label when it has none), newest first."""
    context = service.context(user.id, transaction_id)
    rule = context.rule
    series = context.series
    return TransactionContextRead(
        import_batch_id=context.import_batch_id,
        import_file_name=context.import_file_name,
        rule=(
            TransactionRuleRef(
                id=rule.id,
                match_field=rule.match_field,
                match_type=rule.match_type,
                pattern=rule.pattern,
            )
            if rule is not None
            else None
        ),
        series=(
            TransactionSeriesRef(
                id=series.id, cadence=series.cadence, next_expected_date=series.next_expected_date
            )
            if series is not None
            else None
        ),
        same_merchant=[
            SameMerchantRead(
                id=row.id,
                booked_date=row.booked_date,
                amount_minor=row.amount_minor,
                currency=row.currency,
            )
            for row in context.same_merchant
        ],
    )
