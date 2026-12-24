"""SQLAlchemy models for accounts and the balances their statements declare."""

from datetime import UTC, date, datetime
from uuid import uuid4

from sqlalchemy import Boolean, Date, ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.core.db import Base, UtcDateTime
from app.features.institutions.models import Institution


class Account(Base):
    """A user's bank/cash account. Balance is cached and derived from the ledger."""

    __tablename__ = "accounts"
    # `ofx_account_id` is optional, but where it is set it identifies exactly one
    # of the user's accounts — that is what lets an import route a statement to
    # its account without guessing. NULLs stay distinct under both SQLite and
    # Postgres, so accounts opened without one are unaffected.
    __table_args__ = (
        UniqueConstraint("user_id", "ofx_account_id", name="uq_accounts_user_ofx_account_id"),
    )

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    user_id: Mapped[str] = mapped_column(String(36), ForeignKey("users.id"), index=True)
    name: Mapped[str] = mapped_column(String(255))
    type: Mapped[str] = mapped_column(String(20))
    institution_id: Mapped[str] = mapped_column(
        String(36), ForeignKey("institutions.id", name="fk_accounts_institution_id")
    )
    institution: Mapped[Institution] = relationship(lazy="joined", innerjoin=True)
    currency: Mapped[str] = mapped_column(String(3))
    # Lookups are always user-scoped, so the unique constraint's index covers them.
    ofx_account_id: Mapped[str | None] = mapped_column(String(255), nullable=True)
    opening_balance_minor: Mapped[int] = mapped_column(Integer)
    archived: Mapped[bool] = mapped_column(Boolean, default=False)
    #: The day it was archived: net worth's past months still count it before that date.
    archived_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    cached_balance_minor: Mapped[int] = mapped_column(Integer)
    # A deferred-debit card's only: the account its monthly debit is drawn from. That debit is a
    # transfer between the two, and this is how the app knows which two.
    settlement_account_id: Mapped[str | None] = mapped_column(
        String(36),
        ForeignKey("accounts.id", ondelete="SET NULL", name="fk_accounts_settlement_account_id"),
        nullable=True,
    )
    created_at: Mapped[datetime] = mapped_column(UtcDateTime(), default=lambda: datetime.now(UTC))
    updated_at: Mapped[datetime] = mapped_column(
        UtcDateTime(),
        default=lambda: datetime.now(UTC),
        onupdate=lambda: datetime.now(UTC),
    )


class AccountBalanceSnapshot(Base):
    """The balance a statement declares for an account, true at the end of `period_end`."""

    __tablename__ = "account_balance_snapshots"
    __table_args__ = (UniqueConstraint("account_id", "period_end"),)

    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=lambda: str(uuid4()))
    account_id: Mapped[str] = mapped_column(String(36), ForeignKey("accounts.id"), index=True)
    period_end: Mapped[date] = mapped_column(Date)
    balance_minor: Mapped[int] = mapped_column(Integer)
    created_at: Mapped[datetime] = mapped_column(UtcDateTime(), default=lambda: datetime.now(UTC))
