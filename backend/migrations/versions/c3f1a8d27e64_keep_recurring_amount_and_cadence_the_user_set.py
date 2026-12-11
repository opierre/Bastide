"""keep the recurring amount and cadence the user set

Revision ID: c3f1a8d27e64
Revises: b7e2c4d91a35
Create Date: 2026-12-11 10:00:00.000000

Detection stops overwriting the amount or cadence of a series the user edited. No backfill: no
database predates 0.2.0.
"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "c3f1a8d27e64"
down_revision: str | Sequence[str] | None = "b7e2c4d91a35"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Add `recurring_series.amount_set_by_user` and `cadence_set_by_user`."""
    with op.batch_alter_table("recurring_series") as batch_op:
        batch_op.add_column(
            sa.Column("amount_set_by_user", sa.Boolean(), nullable=False, server_default=sa.false())
        )
        batch_op.add_column(
            sa.Column(
                "cadence_set_by_user", sa.Boolean(), nullable=False, server_default=sa.false()
            )
        )


def downgrade() -> None:
    """Drop the two flags."""
    with op.batch_alter_table("recurring_series") as batch_op:
        batch_op.drop_column("cadence_set_by_user")
        batch_op.drop_column("amount_set_by_user")
