"""FastAPI dependency providing the categorisation run service."""

from typing import Annotated

from fastapi import Depends
from sqlalchemy.orm import Session

from app.core.db import SessionFactory, get_db, get_session_factory
from app.core.progress import ProgressBus, get_progress_bus
from app.core.runs import RunLauncher, get_run_launcher
from app.features.accounts.deps import get_account_service
from app.features.accounts.service import AccountService
from app.features.categorization.repository import CategorizationRunRepository
from app.features.categorization.runner import (
    CategorizationRunService,
    ClientFactory,
    get_client_factory,
)
from app.features.settings.deps import get_settings_service
from app.features.settings.service import SettingsService


def get_categorization_run_service(
    db: Annotated[Session, Depends(get_db)],
    accounts: Annotated[AccountService, Depends(get_account_service)],
    settings: Annotated[SettingsService, Depends(get_settings_service)],
    session_factory: Annotated[SessionFactory, Depends(get_session_factory)],
    launcher: Annotated[RunLauncher, Depends(get_run_launcher)],
    client_factory: Annotated[ClientFactory, Depends(get_client_factory)],
    bus: Annotated[ProgressBus, Depends(get_progress_bus)],
) -> CategorizationRunService:
    """The request's `CategorizationRunService`, for the runs endpoints and the import flow."""
    return CategorizationRunService(
        CategorizationRunRepository(db),
        accounts,
        settings,
        session_factory,
        launcher,
        client_factory,
        bus,
    )
