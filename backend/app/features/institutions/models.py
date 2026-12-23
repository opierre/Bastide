"""SQLAlchemy model for the logo a user gave one of their institutions."""

from datetime import datetime
from uuid import uuid4

from sqlalchemy import ForeignKey, LargeBinary, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base, UtcDateTime


class InstitutionLogo(Base):
    """The picture shown wherever an institution appears, instead of its monogram.

    Institutions have no table: accounts, placements and loans each hold a free-text name, and
    `name_key` is the form those names are matched by (`matching.institution_key`).
    """

    __tablename__ = "institution_logos"
    __table_args__ = (
        UniqueConstraint("user_id", "name_key", name="uq_institution_logos_user_name_key"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("users.id", name="fk_institution_logos_user_id")
    )
    # Case folding can turn one character into three.
    name_key: Mapped[str] = mapped_column(String(765))
    # Deferred: the list needs to know a logo exists and when it changed, not its bytes.
    image: Mapped[bytes] = mapped_column(LargeBinary(), deferred=True)
    content_type: Mapped[str] = mapped_column(String(50))
    updated_at: Mapped[datetime] = mapped_column(UtcDateTime())
