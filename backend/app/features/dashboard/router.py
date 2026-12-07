"""Dashboard endpoints: the month view (summary and savings) and the category habits."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Query
from sqlalchemy.orm import Session

from app.core.clock import get_today
from app.core.db import get_db
from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.dashboard.repository import DashboardRepository
from app.features.dashboard.schemas import DashboardHabits, DashboardMonth
from app.features.dashboard.service import DashboardService

router = APIRouter(prefix="/api/v1/dashboard", tags=["dashboard"])


def _service(
    db: Annotated[Session, Depends(get_db)], today: Annotated[date, Depends(get_today)]
) -> DashboardService:
    return DashboardService(DashboardRepository(db), today=today)


@router.get("/month", response_model=DashboardMonth)
async def get_month(
    service: Annotated[DashboardService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    month: Annotated[str | None, Query(pattern=r"^\d{4}-\d{2}$")] = None,
) -> DashboardMonth:
    """The dashboard for `month`, in the caller's single currency.

    Without `month`, the month of the caller's latest transaction (today's with none).
    """
    return service.month_view(user.id, user.currency, month)


@router.get("/habits", response_model=DashboardHabits)
async def get_habits(
    service: Annotated[DashboardService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    month: Annotated[str, Query(pattern=r"^\d{4}-\d{2}$")],
) -> DashboardHabits:
    """Each category's spending in `month` against its average over the 12 months before."""
    return service.habits(user.id, user.currency, month)
