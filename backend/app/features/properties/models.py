"""SQLAlchemy model for declared real-estate properties."""

from datetime import UTC, date, datetime
from uuid import uuid4

from sqlalchemy import Boolean, Date, ForeignKey, Index, Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base, UtcDateTime


class Property(Base):
    """A property the user declares: the app never sees one in a bank statement.

    One entity rather than a figure duplicated per panel: net worth reads it.
    """

    __tablename__ = "properties"
    __table_args__ = (
        # The Synthèse panel lists a user's properties, archived ones hidden.
        Index("ix_properties_user_archived", "user_id", "archived"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"))
    label: Mapped[str] = mapped_column(String(255))
    #: Free text, optional: tells two similar biens apart. Trimmed, never an empty string.
    address: Mapped[str | None] = mapped_column(String(255), nullable=True)
    kind: Mapped[str] = mapped_column(String(20))
    #: Declared current value, positive.
    market_value_minor: Mapped[int] = mapped_column(Integer)
    #: When that value was declared — an estimate ages, and the UI says so.
    valued_on: Mapped[date] = mapped_column(Date)
    #: The user's share in basis points; 10000 = 100 % (indivision/SCI quote-part).
    ownership_bps: Mapped[int] = mapped_column(Integer, default=10000)
    acquisition_price_minor: Mapped[int | None] = mapped_column(Integer, nullable=True)
    acquired_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    archived: Mapped[bool] = mapped_column(Boolean, default=False)
    #: The day it was archived, cleared on restore: net worth's past months count it before it.
    archived_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    created_at: Mapped[datetime] = mapped_column(UtcDateTime(), default=lambda: datetime.now(UTC))
    updated_at: Mapped[datetime] = mapped_column(
        UtcDateTime(),
        default=lambda: datetime.now(UTC),
        onupdate=lambda: datetime.now(UTC),
    )
