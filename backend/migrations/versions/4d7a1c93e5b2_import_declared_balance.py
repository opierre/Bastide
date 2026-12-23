"""keep the balance each imported statement declares

Revision ID: 4d7a1c93e5b2
Revises: 9c2f6e81b7d4
Create Date: 2026-12-24 12:00:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "4d7a1c93e5b2"
down_revision: str | Sequence[str] | None = "9c2f6e81b7d4"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Add the declared balance and its as-of date to import batches."""
    op.add_column(
        "import_batches", sa.Column("declared_balance_minor", sa.Integer(), nullable=True)
    )
    op.add_column("import_batches", sa.Column("declared_balance_as_of", sa.Date(), nullable=True))


def downgrade() -> None:
    """Drop the declared balance."""
    op.drop_column("import_batches", "declared_balance_as_of")
    op.drop_column("import_batches", "declared_balance_minor")
