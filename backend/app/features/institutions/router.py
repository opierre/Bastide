"""Institution endpoints: the list, one edit for name and logo, and the logo pictures."""

from typing import Annotated

from fastapi import APIRouter, Depends, Header
from fastapi.responses import Response
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.core.images import image_response
from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.institutions.repository import InstitutionRepository
from app.features.institutions.schemas import InstitutionRead, InstitutionUpdate
from app.features.institutions.service import InstitutionService

router = APIRouter(prefix="/api/v1/institutions", tags=["institutions"])


def _service(db: Annotated[Session, Depends(get_db)]) -> InstitutionService:
    return InstitutionService(InstitutionRepository(db))


@router.get("", response_model=list[InstitutionRead])
async def list_institutions(
    service: Annotated[InstitutionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> list[InstitutionRead]:
    """List the institutions the caller's accounts, placements and loans point at, in name order."""
    return service.list_for_user(user.id)


@router.patch("/{institution_id}", response_model=InstitutionRead)
async def update_institution(
    institution_id: str,
    payload: InstitutionUpdate,
    service: Annotated[InstitutionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> InstitutionRead:
    """Rename an institution everywhere it appears and change its logo.

    409 `INSTITUTION_EXISTS` when the name is another institution's: send `merge` to make the
    two one.
    """
    return service.update(user.id, institution_id, payload)


@router.get(
    "/{institution_id}/logo",
    response_class=Response,
    responses={200: {"content": {"image/png": {}}}, 304: {"description": "Not modified"}},
)
async def get_institution_logo(
    institution_id: str,
    service: Annotated[InstitutionService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    if_none_match: Annotated[str | None, Header()] = None,
) -> Response:
    """Return an institution's logo, or 304 when the caller's cached copy is still current."""
    logo = service.get_logo(user.id, institution_id)
    return image_response(logo.image, logo.content_type, logo.updated_at, if_none_match)
