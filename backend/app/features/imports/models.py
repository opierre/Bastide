"""SQLAlchemy models for import batches."""

from datetime import UTC, date, datetime
from uuid import uuid4

from sqlalchemy import Date, ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from app.core.db import Base, UtcDateTime


class ImportBatch(Base):
    """One file import attempt (OFX/QFX) into a single account."""

    __tablename__ = "import_batches"
    __table_args__ = (UniqueConstraint("account_id", "file_hash"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"), index=True)
    account_id: Mapped[str] = mapped_column(String(36), ForeignKey("accounts.id"), index=True)
    source_format: Mapped[str] = mapped_column(String(10))
    file_name: Mapped[str] = mapped_column(String(255))
    file_hash: Mapped[str] = mapped_column(String(64))
    period_start: Mapped[date] = mapped_column(Date)
    period_end: Mapped[date] = mapped_column(Date)
    transaction_count: Mapped[int] = mapped_column(Integer)
    new_count: Mapped[int] = mapped_column(Integer)
    duplicate_count: Mapped[int] = mapped_column(Integer)
    status: Mapped[str] = mapped_column(String(10))
    error_message: Mapped[str | None] = mapped_column(String, nullable=True)
    # What the statement says the account holds, and when. NULL when it declares no balance (an
    # OFX file without LEDGERBAL).
    declared_balance_minor: Mapped[int | None] = mapped_column(Integer, nullable=True)
    declared_balance_as_of: Mapped[date | None] = mapped_column(Date, nullable=True)
    # The declared balance minus what the ledger implies at the same date, kept up to date by
    # `Ledger` (accounts). NULL when nothing was declared or the two agree.
    balance_mismatch_minor: Mapped[int | None] = mapped_column(Integer, nullable=True)
    balance_mismatch_as_of: Mapped[date | None] = mapped_column(Date, nullable=True)
    imported_at: Mapped[datetime] = mapped_column(UtcDateTime(), default=lambda: datetime.now(UTC))
