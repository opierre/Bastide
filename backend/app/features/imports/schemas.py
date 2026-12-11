"""Request/response schemas for the imports feature."""

from datetime import date, datetime

from pydantic import BaseModel


class ImportBatchRead(BaseModel):
    """An import batch as returned by the API: counts, coverage window, and outcome.

    `balance_mismatch_minor` is set only when this statement declared a balance that
    disagrees with what the ledger implies at `balance_mismatch_as_of` — e.g. a missed
    statement, an un-imported gap, or a bad prior correction. `None` means either there
    was nothing to compare (an OFX file without a `LEDGERBAL`) or the two agreed.

    `categorization_run_id` is set only on the upload response, when the import started a
    categorisation run (local AI switched on); the app follows that run to keep the review
    queue current. `None` everywhere else.
    """

    id: str
    account_id: str
    source_format: str
    file_name: str
    file_hash: str
    period_start: date
    period_end: date
    transaction_count: int
    new_count: int
    duplicate_count: int
    status: str
    error_message: str | None
    balance_mismatch_minor: int | None
    balance_mismatch_as_of: date | None
    imported_at: datetime
    categorization_run_id: str | None = None
