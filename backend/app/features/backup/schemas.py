"""Response schemas for the backup feature."""

from datetime import datetime

from pydantic import AwareDatetime, BaseModel


class BackupCounts(BaseModel):
    """What an archive holds, in the terms the restore confirmation lists."""

    accounts: int
    transactions: int
    categories: int
    rules: int
    recurring: int
    goals: int
    mortgages: int
    properties: int
    simulations: int
    investments: int


class BackupSummary(BaseModel):
    """An archive's manifest: returned by inspect and restore, and sent with an export."""

    format_version: int
    app_version: str
    exported_at: datetime
    currency: str
    #: When the newest import in the archive ran; `None` for a profile that never imported, and
    #: for an archive written before the manifest carried it.
    last_import_at: datetime | None = None
    counts: BackupCounts


class BackupExported(BaseModel):
    """The app's confirmation that an export's archive reached the disk."""

    #: The archive's own `exported_at`, from the summary the export returned.
    exported_at: AwareDatetime
