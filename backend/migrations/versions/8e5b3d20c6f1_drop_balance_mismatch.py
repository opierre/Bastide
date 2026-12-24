"""trust each statement's declared balance

Revision ID: 8e5b3d20c6f1
Revises: 9c2f6e81b7d4
Create Date: 2026-12-24 12:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "8e5b3d20c6f1"
down_revision: str | Sequence[str] | None = "9c2f6e81b7d4"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Drop the recorded mismatches, and the snapshots that were computed, not declared."""
    op.drop_column("import_batches", "balance_mismatch_as_of")
    op.drop_column("import_batches", "balance_mismatch_minor")
    # Loses nothing: each was the opening balance plus the rows up to its date.
    op.execute("DELETE FROM account_balance_snapshots")


def downgrade() -> None:
    """Put the mismatch columns back, empty."""
    op.add_column(
        "import_batches", sa.Column("balance_mismatch_minor", sa.Integer(), nullable=True)
    )
    op.add_column("import_batches", sa.Column("balance_mismatch_as_of", sa.Date(), nullable=True))
