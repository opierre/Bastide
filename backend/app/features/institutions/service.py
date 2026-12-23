"""Business logic for institutions: listing them, renaming, merging and their logos."""

from collections import Counter
from collections.abc import Callable
from datetime import UTC, datetime

from app.core.errors import ConflictError, NotFoundError
from app.features.institutions.matching import institution_key
from app.features.institutions.models import InstitutionLogo
from app.features.institutions.repository import InstitutionRepository
from app.features.institutions.schemas import InstitutionRead, InstitutionUpdate
from app.features.rules.logos import LOGO_CONTENT_TYPE, normalize_logo


class InstitutionNotFoundError(NotFoundError):
    """Raised when none of the user's accounts, placements or loans names the institution."""

    code = "INSTITUTION_NOT_FOUND"


class InstitutionLogoNotFoundError(NotFoundError):
    """Raised when the logo doesn't exist, or belongs to another user."""

    code = "INSTITUTION_LOGO_NOT_FOUND"


class InstitutionExistsError(ConflictError):
    """Raised when the new name is another institution's and merging was not asked for."""

    code = "INSTITUTION_EXISTS"


class InstitutionService:
    """An institution is every account, placement and loan whose name shares one key."""

    def __init__(
        self,
        repository: InstitutionRepository,
        clock: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:
        self._repository = repository
        self._clock = clock

    def list_for_user(self, user_id: str) -> list[InstitutionRead]:
        """The user's institutions, in name order."""
        by_key = self._by_key(user_id)
        return [by_key[key] for key in sorted(by_key)]

    def update(self, user_id: str, data: InstitutionUpdate) -> InstitutionRead:
        """Rename an institution everywhere it appears and change its logo, all or nothing.

        A name that belongs to another institution merges the two: the other keeps its name,
        and its logo unless it has none.

        Raises:
            InstitutionNotFoundError: the user has no such institution.
            InstitutionExistsError: the name is another institution's, without `merge`.
            RuleLogoTooLargeError: the picture or its pixel count is over the limit.
            RuleLogoInvalidImageError: the bytes aren't a PNG, JPEG or WebP picture.
        """
        institutions = self._by_key(user_id)
        key, new_key = institution_key(data.institution), institution_key(data.name)
        if key not in institutions:
            raise InstitutionNotFoundError("Institution not found.")
        other = institutions.get(new_key) if new_key != key else None
        if other is not None and not data.merge:
            raise InstitutionExistsError(
                "Another institution has this name.",
                details={"name": other.name, "has_logo": other.logo_id is not None},
            )

        if "logo" in data.model_fields_set:
            self._set_logo(user_id, key, data.logo)
        if new_key != key:
            self._move_logo(user_id, key, new_key, merging=other is not None)
        self._repository.rename(user_id, key, other.name if other is not None else data.name)
        self._repository.commit()
        return self._by_key(user_id)[new_key]

    def get_logo(self, user_id: str, logo_id: str) -> InstitutionLogo:
        """A logo with its bytes.

        Raises:
            InstitutionLogoNotFoundError: no such logo, or it belongs to another user.
        """
        logo = self._repository.get_logo(user_id, logo_id)
        if logo is None:
            raise InstitutionLogoNotFoundError("Logo not found.")
        return logo

    def _by_key(self, user_id: str) -> dict[str, InstitutionRead]:
        accounts = self._repository.account_names(user_id)
        placements = self._repository.placement_names(user_id)
        loans = self._repository.loan_names(user_id)
        spellings: dict[str, Counter[str]] = {}
        for name in (*accounts, *placements, *loans):
            if key := institution_key(name):  # an account may carry a blank name
                spellings.setdefault(key, Counter())[name] += 1
        logos = self._repository.logos(user_id)

        def count(names: list[str], used: Counter[str]) -> int:
            return sum(name in used for name in names)

        return {
            key: InstitutionRead(
                name=used.most_common(1)[0][0].strip(),
                names=list(used),
                account_count=count(accounts, used),
                placement_count=count(placements, used),
                loan_count=count(loans, used),
                logo_id=logos[key].id if key in logos else None,
                logo_updated_at=logos[key].updated_at if key in logos else None,
            )
            for key, used in spellings.items()
        }

    def _set_logo(self, user_id: str, key: str, picture: bytes | None) -> None:
        image = normalize_logo(picture) if picture is not None else None
        current = self._repository.logos(user_id).get(key)
        if current is not None:
            self._repository.delete_logo(current)
        if image is not None:
            self._repository.add_logo(
                InstitutionLogo(
                    user_id=user_id,
                    name_key=key,
                    image=image,
                    content_type=LOGO_CONTENT_TYPE,
                    updated_at=self._clock(),
                )
            )

    def _move_logo(self, user_id: str, key: str, new_key: str, *, merging: bool) -> None:
        logos = self._repository.logos(user_id)
        moving, there = logos.get(key), logos.get(new_key)
        if there is not None and merging:
            if moving is not None:
                self._repository.delete_logo(moving)
            return
        if there is not None:
            # Left behind by an institution nothing names any more: not this one's logo.
            self._repository.delete_logo(there)
        if moving is not None:
            moving.name_key = new_key
