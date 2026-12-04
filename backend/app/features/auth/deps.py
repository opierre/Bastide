"""FastAPI dependencies: the auth service, and the authenticated user from a bearer token."""

from typing import Annotated

from fastapi import Depends, Header
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.core.errors import AuthError
from app.core.live_sessions import LiveSessions, get_live_sessions
from app.features.auth.models import User
from app.features.auth.repository import AuthRepository
from app.features.auth.service import AuthService

_BEARER_PREFIX = "Bearer "


def get_auth_service(
    db: Annotated[Session, Depends(get_db)],
    live_sessions: Annotated[LiveSessions, Depends(get_live_sessions)],
) -> AuthService:
    """The request's `AuthService`, told about the live connections a revoked session closes."""
    return AuthService(AuthRepository(db), live_sessions=live_sessions)


def bearer_token(authorization: Annotated[str | None, Header()] = None) -> str:
    """Extract the opaque token from the ``Authorization: Bearer <token>`` header.

    Raises:
        AuthError: the header is missing or not a bearer token.
    """
    if authorization is None or not authorization.startswith(_BEARER_PREFIX):
        raise AuthError("Not authenticated")
    return authorization.removeprefix(_BEARER_PREFIX).strip()


def get_current_user(
    token: Annotated[str, Depends(bearer_token)],
    service: Annotated[AuthService, Depends(get_auth_service)],
) -> User:
    """Resolve the bearer token to its owning ``User``.

    Raises:
        AuthError: the token is missing, malformed, or doesn't match a live session.
    """
    return service.get_current_user(token)
