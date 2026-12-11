"""Backup endpoints: export an archive, confirm it was saved, inspect one, restore one."""

from typing import Annotated

from fastapi import APIRouter, Depends, File, UploadFile, status
from fastapi.concurrency import run_in_threadpool
from fastapi.responses import Response
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.features.auth.deps import get_current_user
from app.features.auth.models import User
from app.features.backup.repository import BackupRepository
from app.features.backup.schemas import BackupExported, BackupSummary
from app.features.backup.service import BackupService
from app.features.rules.packs.runs import PackImportRunStore, get_pack_import_run_store
from app.features.settings.deps import get_settings_service
from app.features.settings.service import SettingsService

router = APIRouter(prefix="/api/v1/backup", tags=["backup"])

#: Carries the export's `BackupSummary` beside the binary body.
SUMMARY_HEADER = "X-Backup-Summary"


def _service(
    db: Annotated[Session, Depends(get_db)],
    settings: Annotated[SettingsService, Depends(get_settings_service)],
    pack_imports: Annotated[PackImportRunStore, Depends(get_pack_import_run_store)],
) -> BackupService:
    return BackupService(BackupRepository(db), settings, pack_imports)


@router.post("/export", response_class=Response)
async def export_backup(
    service: Annotated[BackupService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> Response:
    """The caller's data as a `.bastide` archive; its summary rides in a header."""
    # Blocking database work: off the loop so run-progress events keep flowing meanwhile.
    content, summary = await run_in_threadpool(service.export, user)
    stamp = summary.exported_at.strftime("%Y-%m-%d")
    return Response(
        content=content,
        media_type="application/zip",
        headers={
            "Content-Disposition": f'attachment; filename="bastide-{stamp}.bastide"',
            SUMMARY_HEADER: summary.model_dump_json(),
        },
    )


@router.post("/exported", status_code=status.HTTP_204_NO_CONTENT)
async def confirm_export(
    service: Annotated[BackupService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    payload: BackupExported,
) -> None:
    """Record an exported archive as the latest backup, once the app has written its file."""
    service.record_exported(user, payload.exported_at)


@router.post("/inspect", response_model=BackupSummary)
async def inspect_backup(
    service: Annotated[BackupService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    file: Annotated[UploadFile, File()],
) -> BackupSummary:
    """What an archive holds, without touching any data."""
    return service.inspect(user, await file.read())


@router.post("/restore", response_model=BackupSummary)
async def restore_backup(
    service: Annotated[BackupService, Depends(_service)],
    user: Annotated[User, Depends(get_current_user)],
    file: Annotated[UploadFile, File()],
) -> BackupSummary:
    """Replace all of the caller's data with the archive's."""
    content = await file.read()
    return await run_in_threadpool(service.restore, user, content)
