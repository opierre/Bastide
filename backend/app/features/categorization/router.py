"""Categorisation run endpoints: start a run, poll its progress, cancel it, read the history."""

from typing import Annotated

from fastapi import APIRouter, Depends, Query, status

from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.categorization.deps import get_categorization_run_service
from app.features.categorization.runner import CategorizationRunService
from app.features.categorization.schemas import CategorizationRunRead, RunCreate

router = APIRouter(prefix="/api/v1/categorization/runs", tags=["categorization"])

DEFAULT_HISTORY_LIMIT = 20
MAX_HISTORY_LIMIT = 100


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


@router.get("", response_model=list[CategorizationRunRead])
async def list_runs(
    service: Annotated[CategorizationRunService, Depends(get_categorization_run_service)],
    user: Annotated[User, Depends(get_current_user)],
    limit: Annotated[int, Query(ge=1, le=MAX_HISTORY_LIMIT)] = DEFAULT_HISTORY_LIMIT,
) -> list[CategorizationRunRead]:
    """The caller's run history, newest first."""
    return [
        CategorizationRunRead.model_validate(run) for run in service.list_for_user(user.id, limit)
    ]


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
