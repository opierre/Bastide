"""Full export and restore of everything one user owns."""

import base64
import binascii
from collections.abc import Callable
from datetime import UTC, date, datetime
from typing import Any

from sqlalchemy.exc import IntegrityError

from app import __version__
from app.core.batching import SQLITE_PARAM_CHUNK
from app.core.user_data import user_data_tables
from app.features.auth.models import User
from app.features.backup.archive import (
    FORMAT_MARKER,
    FORMAT_VERSION,
    ArchiveReader,
    write_archive,
)
from app.features.backup.errors import (
    BackupConflictError,
    BackupCurrencyMismatchError,
    BackupInvalidError,
    BackupRunActiveError,
    BackupTooNewError,
)
from app.features.backup.repository import (
    BackupRepository,
    ColumnSpec,
    describe,
)
from app.features.backup.schemas import BackupCounts, BackupSummary
from app.features.categories.hues import HUES
from app.features.rules.packs.runs import PackImportRunStore
from app.features.settings.service import SettingsService


class BackupService:
    """Builds `.bastide` archives and replaces a user's data with one."""

    def __init__(
        self,
        repository: BackupRepository,
        settings_service: SettingsService,
        pack_imports: PackImportRunStore,
        clock: Callable[[], datetime] = lambda: datetime.now(UTC),
    ) -> None:
        self._repository = repository
        self._settings = settings_service
        self._pack_imports = pack_imports
        self._clock = clock

    def export(self, user: User) -> tuple[bytes, BackupSummary]:
        """Archive every row the user owns; the app stamps the backup once the file is written."""
        # Materialised first so every archive carries a settings row to restore.
        self._settings.get_or_create(user.id)
        exported_at = self._clock()
        last_import_at = self._repository.latest_import_at(user.id)
        manifest = {
            "format": FORMAT_MARKER,
            "format_version": FORMAT_VERSION,
            "app_version": __version__,
            "exported_at": exported_at.isoformat(),
            "currency": user.currency,
            # Optional: an archive without it shows no date.
            "last_import_at": last_import_at.isoformat() if last_import_at else None,
            # System categories are seeded, not archived, and their ids differ on every install:
            # a restore elsewhere finds each one by its key.
            "system_categories": {
                category_id: key
                for key, category_id in self._repository.system_categories().items()
            },
        }
        content = write_archive(
            manifest,
            ((name, self._repository.iter_rows(name, user.id)) for name in user_data_tables()),
        )
        return content, self._summary(ArchiveReader(content).manifest())

    def record_exported(self, user: User, exported_at: datetime) -> None:
        """Stamp an archive the app has written to disk as the user's latest backup."""
        self._settings.record_backup(user.id, exported_at)

    def inspect(self, user: User, content: bytes) -> BackupSummary:
        """Report what an archive holds, refusing one this build or this user cannot restore.

        Raises:
            BackupInvalidError: not a Bastide archive, or its manifest is malformed.
            BackupTooNewError: written by a newer archive format.
            BackupCurrencyMismatchError: its currency is not the user's.
        """
        return self._summary(self._checked_manifest(ArchiveReader(content), user))

    def restore(self, user: User, content: bytes) -> BackupSummary:
        """Replace all of the user's data with the archive's, atomically.

        Every check that can be made without writing is made first; the rest happen row by row
        inside one transaction that is rolled back whole on the first failure, so a refused
        archive leaves the user's data exactly as it was.

        Raises:
            BackupInvalidError / BackupTooNewError / BackupCurrencyMismatchError: as `inspect`,
                plus malformed rows and references to rows the archive does not hold.
            BackupRunActiveError: a categorisation run or a rule pack import is still writing to
                this data.
            BackupConflictError: the archive's rows collide with another user's.
        """
        reader = ArchiveReader(content)
        manifest = self._checked_manifest(reader, user)
        system_categories = self._repository.system_categories()
        local_ids = _local_category_ids(manifest, system_categories)
        if self._repository.has_active_run(user.id) or self._pack_imports.has_running(user.id):
            raise BackupRunActiveError("A background run is in progress.")
        # The time of the latest backup and the update check are facts about this install, not
        # about the archive.
        current = self._settings.get_or_create(user.id)
        install_facts = {
            "last_backup_at": current.last_backup_at,
            "update_check_enabled": current.update_check_enabled,
            "update_checked_at": current.update_checked_at,
            "update_latest_version": current.update_latest_version,
        }

        try:
            self._repository.delete_user_data(user.id)
            known: dict[str, set[str]] = {"categories": set(system_categories.values())}
            for name in user_data_tables():
                specs = describe(name)
                batch: list[dict[str, Any]] = []
                for raw in reader.rows(name):
                    row = self._decode_row(name, specs, raw, user.id, known, local_ids)
                    if name == "user_settings":
                        row.update(install_facts)
                    batch.append(row)
                    # Buffer one chunk, so a large table never sits in memory whole.
                    if len(batch) >= SQLITE_PARAM_CHUNK:
                        self._repository.insert_rows(name, batch)
                        batch = []
                self._repository.insert_rows(name, batch)
            self._repository.commit()
        except IntegrityError as exc:
            self._repository.rollback()
            raise BackupConflictError("The backup conflicts with existing data.") from exc
        except BaseException:
            self._repository.rollback()
            raise
        return self._summary(manifest)

    def _checked_manifest(self, reader: ArchiveReader, user: User) -> dict[str, Any]:
        manifest = reader.manifest()
        format_version = manifest.get("format_version")
        if not isinstance(format_version, int) or format_version < 1:
            raise BackupInvalidError("The backup's format version is malformed.")
        # Checked before anything else about the contents: a newer format may have changed
        # exactly the fields the checks below would read.
        if format_version > FORMAT_VERSION:
            raise BackupTooNewError(
                "The backup comes from a newer version of Bastide.",
                details={"format_version": format_version, "supported": FORMAT_VERSION},
            )
        currency = manifest.get("currency")
        if not isinstance(currency, str):
            raise BackupInvalidError("The backup has no currency.")
        if currency.upper() != user.currency.upper():
            raise BackupCurrencyMismatchError(
                "The backup uses a different currency.",
                details={"backup_currency": currency, "user_currency": user.currency},
            )
        self._summary(manifest)  # validates the remaining fields
        return manifest

    @staticmethod
    def _summary(manifest: dict[str, Any]) -> BackupSummary:
        tables = manifest.get("tables")
        if not isinstance(tables, dict):
            raise BackupInvalidError("The backup's manifest has no table counts.")
        try:
            return BackupSummary(
                format_version=manifest["format_version"],
                app_version=manifest["app_version"],
                exported_at=manifest["exported_at"],
                currency=manifest["currency"],
                last_import_at=manifest.get("last_import_at"),
                counts=BackupCounts(
                    accounts=tables.get("accounts", 0),
                    transactions=tables.get("transactions", 0),
                    categories=tables.get("categories", 0),
                    rules=tables.get("categorization_rules", 0),
                    recurring=tables.get("recurring_series", 0),
                    goals=tables.get("goals", 0),
                    mortgages=tables.get("mortgages", 0),
                    properties=tables.get("properties", 0),
                    simulations=tables.get("mortgage_simulations", 0),
                    investments=tables.get("investments", 0),
                ),
            )
        except (KeyError, TypeError, ValueError) as exc:
            raise BackupInvalidError("The backup's manifest is malformed.") from exc

    @staticmethod
    def _decode_row(
        name: str,
        specs: list[ColumnSpec],
        raw: Any,
        user_id: str,
        known: dict[str, set[str]],
        local_category_ids: dict[str, str],
    ) -> dict[str, Any]:
        """Turn one archived line into an insertable row owned by `user_id`.

        Every foreign key must point at a row already restored from this archive (or, for
        categories, at a system category). That is what keeps a crafted file from attaching
        rows to someone else's account.
        """
        if not isinstance(raw, dict):
            raise BackupInvalidError(f"A {name} row is malformed.")
        row: dict[str, Any] = {}
        for spec in specs:
            value = raw.get(spec.name)
            if value is None:
                if not spec.nullable:
                    raise BackupInvalidError(f"A {name} row is missing {spec.name}.")
                row[spec.name] = None
                continue
            value = _decode_value(name, spec, value)
            if spec.references == "users":
                value = user_id
            elif spec.references == "categories":
                value = local_category_ids.get(value, value)
            if spec.references not in (None, "users") and value not in known.get(
                spec.references, ()
            ):
                raise BackupInvalidError(f"A {name} row references a missing {spec.references}.")
            row[spec.name] = value

        if name == "categories" and row["color"] not in HUES:
            # The dashboard serves it back as a hue slot.
            raise BackupInvalidError(f"A {name} row has an invalid color.")
        if name == "categorization_runs" and row["status"] in ("pending", "running"):
            # Its executor is gone; left in flight it would block every future run.
            row["status"] = "failed"
        if (
            name in ("rule_logos", "goal_images", "institution_logos")
            and row["content_type"] != "image/png"
        ):
            # Served back as-is: only what an upload produces is accepted.
            raise BackupInvalidError(f"A {name} row has an invalid content_type.")
        if "id" in row:  # a logo or banner is keyed by its owner, and nothing references it
            known.setdefault(name, set()).add(row["id"])
        return row


def _local_category_ids(manifest: dict[str, Any], local: dict[str, str]) -> dict[str, str]:
    """This install's id for each system category id the archive uses.

    Empty for an archive written before the manifest carried them: its ids are then taken as
    they are, which only fits the install that wrote it. A key this build doesn't know is left
    out, so a row using it is refused as a missing reference.
    """
    archived = manifest.get("system_categories", {})
    if not isinstance(archived, dict) or not all(isinstance(key, str) for key in archived.values()):
        raise BackupInvalidError("The backup's system categories are malformed.")
    return {category_id: local[key] for category_id, key in archived.items() if key in local}


def _decode_value(table: str, spec: ColumnSpec, value: Any) -> Any:
    kind = spec.python_type
    try:
        if kind is datetime:
            return datetime.fromisoformat(value)
        if kind is date:
            return date.fromisoformat(value)
        if kind is bytes:
            return base64.b64decode(value, validate=True)
    except (TypeError, ValueError, binascii.Error) as exc:
        raise BackupInvalidError(f"A {table} row has an invalid {spec.name}.") from exc
    # `bool` is an `int`, so a boolean in an integer column (money, above all) is refused
    # explicitly; a float column accepts an integer JSON value.
    valid = (
        isinstance(value, bool)
        if kind is bool
        else isinstance(value, int | float) and not isinstance(value, bool)
        if kind is float
        else isinstance(value, kind) and not isinstance(value, bool)
    )
    if not valid:
        raise BackupInvalidError(f"A {table} row has an invalid {spec.name}.")
    return value
