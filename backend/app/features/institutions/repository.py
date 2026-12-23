"""Data access for institutions: the names accounts, placements and loans hold, and the logos.

The only place `institution_logos` is queried. Names belong to three other features' rows;
renaming writes them all here so the change lands in one transaction.
"""

from sqlalchemy import select
from sqlalchemy.orm import Session, undefer

from app.features.accounts.models import Account
from app.features.institutions.matching import institution_key
from app.features.institutions.models import InstitutionLogo
from app.features.mortgages.models import Mortgage
from app.features.placements.models import Investment


class InstitutionRepository:
    """Queries and writes for institutions, always scoped to a user."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def account_names(self, user_id: str) -> list[str]:
        """The institution of each account, archived ones included: a rename covers them too."""
        return list(self._db.scalars(select(Account.institution).where(Account.user_id == user_id)))

    def placement_names(self, user_id: str) -> list[str]:
        return list(
            self._db.scalars(select(Investment.institution).where(Investment.user_id == user_id))
        )

    def loan_names(self, user_id: str) -> list[str]:
        return list(self._db.scalars(select(Mortgage.lender).where(Mortgage.user_id == user_id)))

    def rename(self, user_id: str, key: str, name: str) -> None:
        """Write `name` on every row whose institution matches `key`. Not committed."""
        for model in (Account, Investment):
            for row in self._db.scalars(select(model).where(model.user_id == user_id)):
                if institution_key(row.institution) == key:
                    row.institution = name
        for loan in self._db.scalars(select(Mortgage).where(Mortgage.user_id == user_id)):
            if institution_key(loan.lender) == key:
                loan.lender = name

    def logos(self, user_id: str) -> dict[str, InstitutionLogo]:
        """The user's logos by name key, without their bytes."""
        rows = self._db.scalars(select(InstitutionLogo).where(InstitutionLogo.user_id == user_id))
        return {logo.name_key: logo for logo in rows}

    def get_logo(self, user_id: str, logo_id: str) -> InstitutionLogo | None:
        """One of the user's logos with its bytes, or `None` — including another user's."""
        return self._db.scalar(
            select(InstitutionLogo)
            .where(InstitutionLogo.id == logo_id, InstitutionLogo.user_id == user_id)
            .options(undefer(InstitutionLogo.image))
        )

    def add_logo(self, logo: InstitutionLogo) -> None:
        """Not committed."""
        self._db.add(logo)
        self._db.flush()

    def delete_logo(self, logo: InstitutionLogo) -> None:
        """Not committed, but flushed: its key may be taken over in the same transaction."""
        self._db.delete(logo)
        self._db.flush()

    def commit(self) -> None:
        self._db.commit()
