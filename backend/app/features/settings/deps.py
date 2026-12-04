"""FastAPI dependency providing the settings feature's service."""

from typing import Annotated

from fastapi import Depends
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.features.settings.repository import SettingsRepository
from app.features.settings.service import SettingsService


def get_settings_service(db: Annotated[Session, Depends(get_db)]) -> SettingsService:
    """The request's `SettingsService`; every feature that needs one depends on this."""
    return SettingsService(SettingsRepository(db))
