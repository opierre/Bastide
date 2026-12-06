"""Categorisation run endpoints: start a run, poll its progress, cancel it."""

from typing import Annotated

from fastapi import APIRouter, Depends, status

from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.categorization.deps import get_categorization_run_service
from app.features.categorization.runner import CategorizationRunService
from app.features.categorization.schemas import CategorizationRunRead, RunCreate

router = APIRouter(prefix="/api/v1/categorization/runs", tags=["categorization"])


@router.post("", response_model=CategorizationRunRead, status_code=status.HTTP_202_ACCEPTED)
async def create_run(
    payload: RunCreate,
    service: Annotated[CategorizationRunService, Depends(get_categorization_run_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> CategorizationRunRead:
    """Start a categorisation run and return it immediately.

    202, not 201: the run is accepted, not finished — a few hundred rows through a local
    model is minutes of work. Poll `GET /runs/{id}` for progress. Asking again while a run is
    in flight returns that run instead of starting a second over the same rows.
    """
    run = service.request(user, payload)
    return CategorizationRunRead.model_validate(run)


@router.get("/{run_id}", response_model=CategorizationRunRead)
async def get_run(
    run_id: str,
    service: Annotated[CategorizationRunService, Depends(get_categorization_run_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> CategorizationRunRead:
    """Fetch one run — the progress poll."""
    return CategorizationRunRead.model_validate(service.get(user.id, run_id))


@router.post("/{run_id}/cancel", response_model=CategorizationRunRead)
async def cancel_run(
    run_id: str,
    service: Annotated[CategorizationRunService, Depends(get_categorization_run_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> CategorizationRunRead:
    """Cancel an in-flight run; the executor stops after the batch it is on."""
    return CategorizationRunRead.model_validate(service.cancel(user.id, run_id))
