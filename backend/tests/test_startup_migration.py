"""Tests for the schema upgrade the sidecar runs on startup."""

import shutil
import sqlite3
from datetime import UTC, datetime
from pathlib import Path

import pytest
from alembic.script import ScriptDirectory

from app.core.schema import (
    SchemaTooNewError,
    alembic_config,
    current_revisions,
    migrate,
)
from tests.migrations import downgrade


def _heads(db_path: Path) -> set[str]:
    return set(ScriptDirectory.from_config(alembic_config(db_path)).get_heads())


def _previous_revision(db_path: Path) -> str:
    script = ScriptDirectory.from_config(alembic_config(db_path))
    head = script.get_current_head()
    assert head is not None
    previous = script.get_revision(head).down_revision
    # A merge revision has several parents: any one of them leaves the database a
    # revision behind, with the other branch and the merge still to apply.
    if isinstance(previous, tuple):
        previous = previous[0]
    assert isinstance(previous, str)
    return previous


@pytest.fixture(scope="module")
def older_template(tmp_path_factory: pytest.TempPathFactory, migrated_template: Path) -> Path:
    """The migrated template taken one revision back, once for the module.

    Down from head rather than up from empty: one revision's `downgrade` instead of the whole
    chain's `upgrade` per test.
    """
    path = tmp_path_factory.mktemp("older") / "older.db"
    shutil.copyfile(migrated_template, path)
    downgrade(path, _previous_revision(path))
    return path


def test_an_older_database_is_upgraded_to_head(tmp_path: Path, older_template: Path) -> None:
    db_path = tmp_path / "bastide.db"
    shutil.copyfile(older_template, db_path)

    migrate(db_path)

    assert current_revisions(db_path) == _heads(db_path)


NOW = datetime(2026, 10, 9, 8, 30, 15, 123456, tzinfo=UTC)


def _backups(db_path: Path) -> list[Path]:
    return sorted((db_path.parent / "backups").glob("*.db"))


def test_pending_revisions_back_up_a_restorable_copy_first(
    tmp_path: Path, older_template: Path
) -> None:
    db_path = tmp_path / "bastide.db"
    shutil.copyfile(older_template, db_path)
    # Both parents when head is a merge: the backup is then named after the two.
    previous = current_revisions(db_path)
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
