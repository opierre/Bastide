"""SQLAlchemy models for institutions and the logos users give them."""

from datetime import datetime
from uuid import uuid4

from sqlalchemy import ForeignKey, LargeBinary, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.db import Base, UtcDateTime


class Institution(Base):
    """A bank or investment company the user's accounts, placements and loans point at.

    Never created on its own: naming one on an account, a placement or a loan does it
    (`repository.institution_named`). One that nothing points at any more is kept, with its
    logo, but no longer listed.
    """

    __tablename__ = "institutions"
    __table_args__ = (
        UniqueConstraint("user_id", "name_key", name="uq_institutions_user_name_key"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", name="fk_institutions_user_id")
    )
    name: Mapped[str] = mapped_column(String(255))
    #: The form `name` is matched by (`matching.institution_key`); case folding can turn one
    #: character into three.
    name_key: Mapped[str] = mapped_column(String(765))
    logo: Mapped[InstitutionLogo | None] = relationship(
        cascade="all, delete-orphan", passive_deletes=True
    )


class InstitutionLogo(Base):
    """The picture shown wherever its institution appears, instead of the monogram."""

    __tablename__ = "institution_logos"

    institution_id: Mapped[str] = mapped_column(
        String(36),
        ForeignKey(
            "institutions.id", ondelete="CASCADE", name="fk_institution_logos_institution_id"
        ),
        primary_key=True,
    )
    # Deferred: the list needs to know a logo exists and when it changed, not its bytes.
    image: Mapped[bytes] = mapped_column(LargeBinary(), deferred=True)
    content_type: Mapped[str] = mapped_column(String(50))
    updated_at: Mapped[datetime] = mapped_column(UtcDateTime())
