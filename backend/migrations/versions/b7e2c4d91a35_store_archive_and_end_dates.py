"""store when accounts and properties are archived and loans end

Revision ID: b7e2c4d91a35
Revises: 6508a32c4c75
Create Date: 2026-12-09 10:00:00.000000

The net-worth series keeps counting an archived account or property, or a repaid or archived
loan, for the months that ended before that date. No backfill: no database predates 0.2.0.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "b7e2c4d91a35"
down_revision: str | Sequence[str] | None = "6508a32c4c75"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Add `accounts.archived_on`, `properties.archived_on` and `mortgages.ended_on`."""
    with op.batch_alter_table("accounts") as batch_op:
        batch_op.add_column(sa.Column("archived_on", sa.Date(), nullable=True))
    with op.batch_alter_table("properties") as batch_op:
        batch_op.add_column(sa.Column("archived_on", sa.Date(), nullable=True))
    with op.batch_alter_table("mortgages") as batch_op:
        batch_op.add_column(sa.Column("ended_on", sa.Date(), nullable=True))


def downgrade() -> None:
    """Drop the three date columns."""
    with op.batch_alter_table("mortgages") as batch_op:
        batch_op.drop_column("ended_on")
    with op.batch_alter_table("properties") as batch_op:
        batch_op.drop_column("archived_on")
    with op.batch_alter_table("accounts") as batch_op:
        batch_op.drop_column("archived_on")
