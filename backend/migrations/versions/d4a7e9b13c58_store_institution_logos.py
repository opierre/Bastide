"""store institution logos

Revision ID: d4a7e9b13c58
Revises: c3f1a8d27e64
Create Date: 2026-12-23 23:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "d4a7e9b13c58"
down_revision: str | Sequence[str] | None = "c3f1a8d27e64"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Create `institution_logos`."""
    op.create_table(
        "institution_logos",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("user_id", sa.String(length=36), nullable=False),
        sa.Column("name_key", sa.String(length=765), nullable=False),
        sa.Column("image", sa.LargeBinary(), nullable=False),
        sa.Column("content_type", sa.String(length=50), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], name="fk_institution_logos_user_id"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "name_key", name="uq_institution_logos_user_name_key"),
    )


def downgrade() -> None:
    """Drop the table."""
    op.drop_table("institution_logos")
