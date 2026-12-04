"""index transactions by account and booked date

Revision ID: f9c3b6e1a274
Revises: d4a7c3e9b812
Create Date: 2026-12-01 00:00:00.000000

"""

from collections.abc import Sequence

from alembic import op

# revision identifiers, used by Alembic.
revision: str = "f9c3b6e1a274"
down_revision: str | Sequence[str] | None = "d4a7c3e9b812"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Replace the ``account_id`` index with an ``(account_id, booked_date)`` one.

    Balances and the dashboard filter by accounts and a booked-date range; the composite index
    serves those range scans and the account-only lookups the old index covered.
    """
    op.create_index(
        "ix_transactions_account_booked",
        "transactions",
        ["account_id", "booked_date"],
        unique=False,
    )
    op.drop_index("ix_transactions_account_id", table_name="transactions")


def downgrade() -> None:
    """Restore the single-column ``account_id`` index."""
    op.create_index("ix_transactions_account_id", "transactions", ["account_id"], unique=False)
    op.drop_index("ix_transactions_account_booked", table_name="transactions")
