"""store institutions

Revision ID: e5b8c0d42f17
Revises: c3f1a8d27e64
Create Date: 2026-12-24 00:30:00.000000

"""

import unicodedata
from collections.abc import Sequence
from uuid import uuid4

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "e5b8c0d42f17"
down_revision: str | Sequence[str] | None = "c3f1a8d27e64"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

#: Each table naming an institution: the text column, and the foreign key replacing it.
_USES = (
    ("accounts", "institution", "institution_id"),
    ("investments", "institution", "institution_id"),
    ("mortgages", "lender", "lender_id"),
)


def _key(name: str) -> str:
    decomposed = unicodedata.normalize("NFD", name.replace("’", "'"))
    bare = "".join(char for char in decomposed if not unicodedata.combining(char))
    return " ".join(bare.casefold().split())


def upgrade() -> None:
    """Create `institutions` and their logos, and point accounts, placements and loans at them."""
    institutions = op.create_table(
        "institutions",
        sa.Column("id", sa.String(length=36), nullable=False),
        sa.Column("user_id", sa.String(length=36), nullable=False),
        sa.Column("name", sa.String(length=255), nullable=False),
        sa.Column("name_key", sa.String(length=765), nullable=False),
        sa.ForeignKeyConstraint(["user_id"], ["users.id"], name="fk_institutions_user_id"),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("user_id", "name_key", name="uq_institutions_user_name_key"),
    )
    op.create_table(
        "institution_logos",
        sa.Column("institution_id", sa.String(length=36), nullable=False),
        sa.Column("image", sa.LargeBinary(), nullable=False),
        sa.Column("content_type", sa.String(length=50), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["institution_id"],
            ["institutions.id"],
            name="fk_institution_logos_institution_id",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("institution_id"),
    )
    connection = op.get_bind()
    ids: dict[tuple[str, str], str] = {}
    for table, text, link in _USES:
        with op.batch_alter_table(table) as batch_op:
            batch_op.add_column(sa.Column(link, sa.String(length=36), nullable=True))
        # The new column is required, so every row needs its institution first.
        rows = sa.table(
            table, sa.column("id"), sa.column("user_id"), sa.column(text), sa.column(link)
        )
        for row_id, user_id, name in connection.execute(
            sa.select(rows.c.id, rows.c.user_id, rows.c[text])
        ).all():
            key = (user_id, _key(name))
            if key not in ids:
                ids[key] = str(uuid4())
                connection.execute(
                    sa.insert(institutions).values(
                        id=ids[key], user_id=user_id, name=name.strip(), name_key=key[1]
                    )
                )
            connection.execute(sa.update(rows).where(rows.c.id == row_id).values({link: ids[key]}))
        with op.batch_alter_table(table) as batch_op:
            batch_op.alter_column(link, existing_type=sa.String(length=36), nullable=False)
            batch_op.create_foreign_key(f"fk_{table}_{link}", "institutions", [link], ["id"])
            batch_op.drop_column(text)


def downgrade() -> None:
    """Put the names back on accounts, placements and loans, and drop the two tables."""
    institutions = sa.table("institutions", sa.column("id"), sa.column("name"))
    for table, text, link in _USES:
        with op.batch_alter_table(table) as batch_op:
            batch_op.add_column(sa.Column(text, sa.String(length=255), nullable=True))
        rows = sa.table(table, sa.column(text), sa.column(link))
        name = sa.select(institutions.c.name).where(institutions.c.id == rows.c[link])
        op.execute(sa.update(rows).values({text: name.scalar_subquery()}))
        with op.batch_alter_table(table) as batch_op:
            batch_op.alter_column(text, existing_type=sa.String(length=255), nullable=False)
            batch_op.drop_constraint(f"fk_{table}_{link}", type_="foreignkey")
            batch_op.drop_column(link)
    op.drop_table("institution_logos")
    op.drop_table("institutions")
