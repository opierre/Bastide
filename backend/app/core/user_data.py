"""What "everything one user owns" means, as table metadata rather than as ORM behaviour.

Two features need the same answer — a backup copies those rows out and replaces them,
a database reset deletes them (`docs/design/09-settings.md` §Zone de danger)
— so the table order, the ownership predicate and the column specs live here instead of in
either one. Working on the Core metadata rather than on each feature's ORM classes also means a
column added later is carried without this file changing.

The tables themselves are derived from the schema, not listed: a table is user data when it
has a foreign key to `users`, or a required foreign key to a table that is, unless it belongs to
the profile. A new table is therefore carried by backups and resets without editing anything.
"""

import base64
from collections.abc import Iterable
from dataclasses import dataclass
from datetime import date, datetime
from typing import Any

from sqlalchemy import ColumnElement, Select, Table, delete, func, select
from sqlalchemy.orm import Session

from app.core.db import Base

#: The account itself rather than its contents: neither a backup nor a reset touches them.
PROFILE_TABLES: frozenset[str] = frozenset({"users", "auth_tokens", "user_avatars"})


@dataclass(frozen=True)
class _Owner:
    """How a table's rows reach their user: a column, and the table it points at."""

    column: str
    parent: str  # `users` for a direct owner
    parent_column: str


def _owners() -> dict[str, _Owner]:
    """Every user-data table, in insert order, with its first step towards `users`.

    Read from the metadata on each call rather than once at import: every feature's models
    must be registered first, and they are by the time a request is served.
    """
    owners: dict[str, _Owner] = {}
    for candidate in Base.metadata.sorted_tables:
        if candidate.name in PROFILE_TABLES:
            continue
        owner = _owner_of(candidate, owners)
        if owner is not None:
            owners[candidate.name] = owner
    return owners


def _owner_of(candidate: Table, owners: dict[str, _Owner]) -> _Owner | None:
    """A direct foreign key to `users` first; otherwise the first required one to a table
    already known to be user data, since a nullable one could leave a row with no owner."""
    links = [
        (column, foreign)
        for column in candidate.columns
        for foreign in column.foreign_keys
        if foreign.column.table is not candidate
    ]
    for column, foreign in links:
        if foreign.column.table.name == "users":
            return _Owner(column.name, "users", foreign.column.name)
    for column, foreign in links:
        if not column.nullable and foreign.column.table.name in owners:
            return _Owner(column.name, foreign.column.table.name, foreign.column.name)
    return None


def user_data_tables() -> tuple[str, ...]:
    """Every table holding a user's data, each after every table its foreign keys point at.

    Deletion runs it backwards.
    """
    return tuple(_owners())


@dataclass(frozen=True)
class ColumnSpec:
    """What a restore needs to know to decode and check one column."""

    name: str
    python_type: type
    nullable: bool
    references: str | None  # the table a foreign key points at, if any


def table(name: str) -> Table:
    return Base.metadata.tables[name]


def owned_by(name: str, user_id: str) -> ColumnElement[bool]:
    """The predicate selecting the rows of `name` that belong to `user_id`."""
    return _owned_by(name, user_id, _owners())


def _owned_by(name: str, user_id: str, owners: dict[str, _Owner]) -> ColumnElement[bool]:
    target = table(name)
    owner = owners[name]
    if owner.parent == "users":
        return target.c[owner.column] == user_id
    parent = table(owner.parent)
    return target.c[owner.column].in_(
        select(parent.c[owner.parent_column]).where(_owned_by(owner.parent, user_id, owners))
    )


def latest_import(user_id: str) -> Select[tuple[datetime | None]]:
    """When the user's newest import ran; a failed one brought no data and does not count.

    Shared because a backup's manifest records it and the live summary reports it, and the
    restore confirmation sets one beside the other.
    """
    batches = table("import_batches")
    return select(func.max(batches.c.imported_at)).where(
        owned_by("import_batches", user_id), batches.c.status != "failed"
    )


def delete_user_data(db: Session, user_id: str, tables: Iterable[str]) -> None:
    """Delete the user's rows of `tables` (given in insert order), children first. Not committed."""
    for name in reversed(tuple(tables)):
        target = table(name)
        if name == "categories":
            # Subcategories before their parents, for databases that enforce the FK.
            db.execute(
                delete(target).where(owned_by(name, user_id), target.c.parent_id.is_not(None))
            )
        elif name == "accounts":
            # Cards before the accounts they are settled from, likewise.
            db.execute(
                delete(target).where(
                    owned_by(name, user_id), target.c.settlement_account_id.is_not(None)
                )
            )
        db.execute(delete(target).where(owned_by(name, user_id)))


def has_active_run(db: Session, user_id: str) -> bool:
    """Whether a categorization run of the user's is pending or running: wiping its rows
    under it would break the run."""
    runs = table("categorization_runs")
    count = db.scalar(
        select(func.count())
        .select_from(runs)
        .where(runs.c.user_id == user_id, runs.c.status.in_(("pending", "running")))
    )
    return bool(count)


def describe(name: str) -> list[ColumnSpec]:
    """The columns of one of these tables, in schema order."""
    specs = []
    for column in table(name).columns:
        foreign = next(iter(column.foreign_keys), None)
        specs.append(
            ColumnSpec(
                name=column.name,
                python_type=column.type.python_type,
                nullable=bool(column.nullable),
                references=foreign.column.table.name if foreign is not None else None,
            )
        )
    return specs


def encode(value: Any) -> Any:
    """JSON-ready form of one column value."""
    if isinstance(value, datetime | date):
        return value.isoformat()
    if isinstance(value, bytes):
        # A picture (a rule's logo): JSON has no bytes.
        return base64.b64encode(value).decode("ascii")
    return value
