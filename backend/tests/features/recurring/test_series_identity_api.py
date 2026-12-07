"""Tests for which series owns a charge once merchant labels have been merged.

A merge records the merged-away label as an alias of the series kept, so every later reader —
the missed-charge check, the preview, the candidates — must treat a charge under that label as
the kept series' own, without waiting for a detection pass.
"""

from datetime import date, timedelta
from pathlib import Path

from fastapi.testclient import TestClient

from app.features.recurring.schemas import RecurringSummary, UpcomingCharges
from tests.api import RegisteredUser as Owner
from tests.api import pin_today
from tests.api import register_user as register
from tests.factories import insert_transaction
from tests.features.recurring.factories import create_account

START = date(2025, 11, 4)
OLD_LABEL = "PRLV SEPA STREAMCO"
NEW_LABEL = "PRLV SEPA STREAMCO - STREAMCO TV"
#: Twenty days past the charge the merged series expects at START + 180.
TODAY = START + timedelta(days=200)


def _merged_under_the_old_label(client: TestClient, tmp_path: Path) -> tuple[Owner, str, str]:
    """A renamed subscription, detected as two series and merged into the old label's one.

    Returns the owner, the account and the merged series' id. The new label is the alias.
    """
    owner = register(client)
    account_id = create_account(client, owner)
    for month in range(6):
        insert_transaction(
            tmp_path,
            account_id,
            booked_date=START + timedelta(days=30 * month),
            amount_minor=-2499,
            description_clean=OLD_LABEL if month < 3 else NEW_LABEL,
        )
    assert (
        client.post("/api/v1/recurring/detect", json={}, headers=owner.headers).status_code == 200
    )
    [suggestion] = client.get("/api/v1/recurring/merge-suggestions", headers=owner.headers).json()
    assert suggestion["source"]["label"] == OLD_LABEL
    response = client.post(
        f"/api/v1/recurring/{suggestion['source']['id']}/merge",
        json={"source_id": suggestion["target"]["id"]},
        headers=owner.headers,
    )
    assert response.status_code == 200, response.json()
    return owner, account_id, response.json()["id"]


def _missed_ids(client: TestClient, owner: Owner) -> tuple[list[str], list[str]]:
    """The series reported missed by the summary and by « À venir », on ``TODAY``."""
    pin_today(client, TODAY)
    summary = client.get("/api/v1/recurring/summary", headers=owner.headers)
    upcoming = client.get("/api/v1/recurring/upcoming", headers=owner.headers)
    assert summary.status_code == 200, summary.json()
    assert upcoming.status_code == 200, upcoming.json()
    return (
        [charge.series_id for charge in RecurringSummary.model_validate(summary.json()).missed],
        [charge.series_id for charge in UpcomingCharges.model_validate(upcoming.json()).missed],
    )


def test_a_charge_under_a_merged_label_clears_the_missed_signal(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id, series_id = _merged_under_the_old_label(client, tmp_path)
    assert _missed_ids(client, owner) == ([series_id], [series_id])

    # Imported under the merged-away label, with no detection pass after it.
    insert_transaction(
        tmp_path,
        account_id,
        booked_date=START + timedelta(days=182),
        amount_minor=-2499,
        description_clean=NEW_LABEL,
    )

    assert _missed_ids(client, owner) == ([], [])


def test_a_charge_under_a_merged_label_is_offered_to_its_series_first(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id, series_id = _merged_under_the_old_label(client, tmp_path)
    aliased = insert_transaction(
        tmp_path,
        account_id,
        booked_date=START + timedelta(days=182),
        amount_minor=-2499,
        description_clean=NEW_LABEL,
    )
    # Newer, at the same amount, and under a label close to the series' own: without the alias
    # it would rank ahead of the aliased charge.
    alike = insert_transaction(
        tmp_path,
        account_id,
        booked_date=START + timedelta(days=190),
        amount_minor=-2499,
        description_clean="PRLV SEPA STREAMCO MUSIC",
    )

    preview = client.post(
        "/api/v1/recurring/preview", json={"transaction_id": aliased}, headers=owner.headers
    ).json()
    assert preview["series"]["id"] == series_id
    assert [item["id"] for item in preview["addable_transactions"]] == [aliased]

    candidates = client.get(
        f"/api/v1/recurring/{series_id}/candidates", headers=owner.headers
    ).json()
    assert [item["id"] for item in candidates["items"]][:2] == [aliased, alike]
