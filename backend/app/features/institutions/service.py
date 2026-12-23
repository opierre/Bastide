"""Business logic for institutions: listing them, renaming, merging and their logos."""

from collections.abc import Callable
from datetime import UTC, datetime

from app.core.errors import ConflictError, NotFoundError
from app.features.institutions.matching import institution_key
from app.features.institutions.models import Institution, InstitutionLogo
from app.features.institutions.repository import InstitutionRepository
from app.features.institutions.schemas import InstitutionRead, InstitutionUpdate
from app.features.rules.logos import LOGO_CONTENT_TYPE, normalize_logo


class InstitutionNotFoundError(NotFoundError):
    """Raised when the institution doesn't exist, or belongs to another user."""

    code = "INSTITUTION_NOT_FOUND"


class InstitutionLogoNotFoundError(NotFoundError):
    """Raised when the institution has no logo."""

    code = "INSTITUTION_LOGO_NOT_FOUND"


class InstitutionExistsError(ConflictError):
    """Raised when the new name is another institution's and merging was not asked for."""

    code = "INSTITUTION_EXISTS"


class InstitutionService:
    """The institutions a user's accounts, placements and loans point at."""

    def __init__(
        self,
        repository: InstitutionRepository,
        clock: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:
        self._repository = repository
        self._clock = clock

    def list_for_user(self, user_id: str) -> list[InstitutionRead]:
        """The user's institutions in use, in name order."""
        counts = self._repository.use_counts(user_id)
        return [
            _read(institution, counts[institution.id])
            for institution in self._repository.list_for_user(user_id)
            if institution.id in counts
        ]

    def update(self, user_id: str, institution_id: str, data: InstitutionUpdate) -> InstitutionRead:
        """Rename an institution and change its logo, all or nothing.

        A name that belongs to another institution merges the two: the other one stays, with
        its name, and its logo unless it has none.

        Raises:
            InstitutionNotFoundError: no such institution, or it belongs to another user.
            InstitutionExistsError: the name is another institution's, without `merge`.
            RuleLogoTooLargeError: the picture or its pixel count is over the limit.
            RuleLogoInvalidImageError: the bytes aren't a PNG, JPEG or WebP picture.
        """
        institution = self._owned(user_id, institution_id)
        key = institution_key(data.name)
        other = self._repository.find_by_key(user_id, key) if key != institution.name_key else None
        merging = other is not None and self._repository.in_use(other)
        if other is not None and merging and not data.merge:
            raise InstitutionExistsError(
                "Another institution has this name.",
                details={"name": other.name, "has_logo": other.logo is not None},
            )

        if "logo" in data.model_fields_set:
            self._set_logo(institution, data.logo)
        if other is not None and merging:
            if other.logo is None and institution.logo is not None:
                self._set_logo(other, institution.logo.image)
            self._repository.repoint(institution, other)
            self._repository.delete(institution)
            institution = other
        else:
            if other is not None:  # nothing points at it any more: it only holds the name
                self._repository.delete(other)
            institution.name, institution.name_key = data.name, key
        self._repository.commit()
        return _read(institution, self._repository.use_counts(user_id)[institution.id])

    def get_logo(self, user_id: str, institution_id: str) -> InstitutionLogo:
        """An institution's logo with its bytes.

        Raises:
            InstitutionNotFoundError: no such institution, or it belongs to another user.
            InstitutionLogoNotFoundError: it has no logo.
        """
        logo = self._owned(user_id, institution_id).logo
        if logo is None:
            raise InstitutionLogoNotFoundError("Logo not found.")
        return logo

    def _owned(self, user_id: str, institution_id: str) -> Institution:
        institution = self._repository.get_for_user(institution_id, user_id)
        if institution is None:
            raise InstitutionNotFoundError("Institution not found.")
        return institution

    def _set_logo(self, institution: Institution, picture: bytes | None) -> None:
        if picture is None:
            institution.logo = None
            return
        image = normalize_logo(picture)
        logo = institution.logo or InstitutionLogo(content_type=LOGO_CONTENT_TYPE)
        logo.image, logo.updated_at = image, self._clock()
        institution.logo = logo


def _read(institution: Institution, counts: tuple[int, int, int]) -> InstitutionRead:
    accounts, placements, loans = counts
    return InstitutionRead(
        id=institution.id,
        name=institution.name,
        account_count=accounts,
        placement_count=placements,
        loan_count=loans,
        logo_updated_at=institution.logo.updated_at if institution.logo is not None else None,
    )
