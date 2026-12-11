"""Tests for the schema upgrade the sidecar runs on startup."""

import shutil
import sqlite3
from datetime import UTC, datetime
from pathlib import Path

import pytest
from alembic.script import ScriptDirectory

from app.core import schema
from app.core.schema import (
    SchemaTooNewError,
    alembic_config,
    current_revisions,
    migrate,
)

#: The revision a later build adds on top of this one's head.
NEXT_REVISION = "0f1e2d3c4b5a"

NEXT_REVISION_SCRIPT = """
import sqlalchemy as sa
from alembic import op

revision = "{revision}"
down_revision = "{down_revision}"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table("next_build", sa.Column("id", sa.String(36), primary_key=True))


def downgrade() -> None:
    op.drop_table("next_build")
"""


def _head() -> str:
    head = ScriptDirectory.from_config(alembic_config(Path("unused.db"))).get_current_head()
    assert head is not None
    return head


@pytest.fixture
def next_build(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> str:
    """Run `migrate` as a later build would: this build's migrations plus one revision.

    The chain holds a single baseline, so no revision sits behind head to stand for an older
    database. Adding one in front instead makes today's head the older database. Returns the
    revision the older database is stamped with.
    """
    head = _head()
    migrations = tmp_path / "next-build-migrations"
    shutil.copytree(schema.MIGRATIONS_DIR, migrations, ignore=shutil.ignore_patterns("__pycache__"))
    (migrations / "versions" / f"{NEXT_REVISION}_next_build.py").write_text(
        NEXT_REVISION_SCRIPT.format(revision=NEXT_REVISION, down_revision=head)
    )
    monkeypatch.setattr(schema, "MIGRATIONS_DIR", migrations)
    return head


def test_an_older_database_is_upgraded_to_head(
    tmp_path: Path, migrated_template: Path, next_build: str
) -> None:
    db_path = tmp_path / "bastide.db"
    shutil.copyfile(migrated_template, db_path)

    migrate(db_path)

    assert current_revisions(db_path) == {NEXT_REVISION}
    with sqlite3.connect(db_path) as connection:
        assert connection.execute("SELECT COUNT(*) FROM next_build").fetchone() == (0,)
    connection.close()


NOW = datetime(2026, 10, 9, 8, 30, 15, 123456, tzinfo=UTC)


def _backups(db_path: Path) -> list[Path]:
    return sorted((db_path.parent / "backups").glob("*.db"))


def test_pending_revisions_back_up_a_restorable_copy_first(
    tmp_path: Path, migrated_template: Path, next_build: str
) -> None:
    db_path = tmp_path / "bastide.db"
    shutil.copyfile(migrated_template, db_path)
    previous = current_revisions(db_path)
    assert previous == {next_build}
    with sqlite3.connect(db_path) as connection:
        connection.execute("CREATE TABLE marker (note TEXT)")
        connection.execute("INSERT INTO marker VALUES ('before the upgrade')")
    connection.close()

    migrate(db_path, now=lambda: NOW)

    [backup] = _backups(db_path)
    assert backup.name == f"bastide-{'+'.join(sorted(previous))}-20261009T083015123456Z.db"
    restored = tmp_path / "restored.db"
    shutil.copyfile(backup, restored)
    assert current_revisions(restored) == previous
    with sqlite3.connect(restored) as connection:
        assert connection.execute("SELECT note FROM marker").fetchall() == [("before the upgrade",)]
    connection.close()


def test_a_retried_upgrade_keeps_the_first_backup_of_its_revision(
    tmp_path: Path, migrated_template: Path, next_build: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    db_path = tmp_path / "bastide.db"
    shutil.copyfile(migrated_template, db_path)

    def fail(*_: object) -> None:
        raise RuntimeError("migration failed")

    monkeypatch.setattr(schema.command, "upgrade", fail)
    for attempt in range(2):
        with pytest.raises(RuntimeError):
            migrate(db_path, now=lambda attempt=attempt: NOW.replace(second=attempt))

    [backup] = _backups(db_path)
    assert backup.name == f"bastide-{next_build}-20261009T083000123456Z.db"


def _stamp(db_path: Path, migrated_template: Path, revision: str) -> None:
    shutil.copyfile(migrated_template, db_path)
    with sqlite3.connect(db_path) as connection:
        connection.execute("UPDATE alembic_version SET version_num = ?", (revision,))
    connection.close()


def test_a_database_from_a_newer_build_is_refused_untouched(
    tmp_path: Path, migrated_template: Path
) -> None:
    db_path = tmp_path / "bastide.db"
    _stamp(db_path, migrated_template, "f0f0f0f0f0f0")
    before = db_path.read_bytes()

    with pytest.raises(SchemaTooNewError) as raised:
        migrate(db_path, now=lambda: NOW)

    assert raised.value.revisions == {"f0f0f0f0f0f0"}
    assert db_path.read_bytes() == before
    assert _backups(db_path) == []
