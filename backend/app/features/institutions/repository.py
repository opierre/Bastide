"""Data access for institutions and their logos. The only place these tables are queried."""

from sqlalchemy import func, select, update
from sqlalchemy.orm import Session, selectinload

from app.features.accounts.models import Account
from app.features.institutions.matching import institution_key
from app.features.institutions.models import Institution
from app.features.mortgages.models import Mortgage
from app.features.placements.models import Investment

#: The rows pointing at an institution, and the column that does.
_USES = (
    (Account, Account.institution_id),
    (Investment, Investment.institution_id),
    (Mortgage, Mortgage.lender_id),
)


def _in_use(db: Session, institution_id: str) -> bool:
    return any(
        db.scalar(select(column).where(column == institution_id).limit(1)) is not None
        for _, column in _USES
    )


def institution_named(db: Session, user_id: str, name: str) -> Institution:
    """The user's institution called `name`, created when they have none. Not committed.

    Names are matched by `institution_key`, and one in use keeps the spelling it has: only a
    rename changes it, for everything that points at it.
    """
    key = institution_key(name)
    found = db.scalar(
        select(Institution).where(Institution.user_id == user_id, Institution.name_key == key)
    )
    if found is None:
        found = Institution(user_id=user_id, name=name, name_key=key)
        db.add(found)
    elif found.name != name and not _in_use(db, found.id):
        found.name = name
    return found


class InstitutionRepository:
    """Queries and writes for institutions, always scoped to a user."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def list_for_user(self, user_id: str) -> list[Institution]:
        """Every institution of the user's with its logo, in name order, unused ones included."""
        return list(
            self._db.scalars(
                select(Institution)
                .where(Institution.user_id == user_id)
                .order_by(Institution.name_key)
                .options(selectinload(Institution.logo))
            )
        )

    def get_for_user(self, institution_id: str, user_id: str) -> Institution | None:
        """One institution the user owns, or `None` — including another user's."""
        return self._db.scalar(
            select(Institution).where(
                Institution.id == institution_id, Institution.user_id == user_id
            )
        )

    def find_by_key(self, user_id: str, name_key: str) -> Institution | None:
        return self._db.scalar(
            select(Institution).where(
                Institution.user_id == user_id, Institution.name_key == name_key
            )
        )

    def use_counts(self, user_id: str) -> dict[str, tuple[int, int, int]]:
        """How many accounts, placements and loans point at each institution in use.

        Archived accounts and loans and closed placements count: a rename covers them too.
        """
        per_kind = [
            dict(
                self._db.execute(
                    select(column, func.count()).where(model.user_id == user_id).group_by(column)
                )
                .tuples()
                .all()
            )
            for model, column in _USES
        ]
        accounts, placements, loans = per_kind
        return {
            used: (accounts.get(used, 0), placements.get(used, 0), loans.get(used, 0))
            for used in {*accounts, *placements, *loans}
        }

    def in_use(self, institution: Institution) -> bool:
        return _in_use(self._db, institution.id)

    def repoint(self, source: Institution, target: Institution) -> None:
        """Move everything that points at `source` to `target`. Not committed."""
        for model, column in _USES:
            self._db.execute(
                update(model).where(column == source.id).values({column.key: target.id})
            )

    def delete(self, institution: Institution) -> None:
        """Not committed, but flushed: its name may be taken over in the same transaction."""
        self._db.delete(institution)
        self._db.flush()

    def commit(self) -> None:
        self._db.commit()
