"""Tests for the dashboard's « À venir »: what the active series still charge this month."""

from datetime import date, timedelta
from pathlib import Path

from fastapi.testclient import TestClient

from app.core.months import last_of_month, month_index
from app.features.recurring.schemas import UpcomingCharges
from tests.api import RegisteredUser as Owner
from tests.api import pin_today
from tests.api import register_user as register
from tests.factories import insert_transaction
from tests.features.recurring.factories import (
    create_account,
    insert_series,
)

TODAY = date(2026, 5, 14)


def _upcoming(client: TestClient, owner: Owner, today: date = TODAY) -> UpcomingCharges:
    """Read « À venir » through its endpoint, on a pinned ``today``."""
    pin_today(client, today)
    response = client.get("/api/v1/recurring/upcoming", headers=owner.headers)
    assert response.status_code == 200, response.json()
    return UpcomingCharges.model_validate(response.json())


def _labels(result: UpcomingCharges) -> list[str]:
    return [charge.label for charge in result.charges]


def _setup(client: TestClient) -> tuple[Owner, str]:
    owner = register(client)
    return owner, create_account(client, owner)


def test_charges_due_from_today_to_the_end_of_the_month_soonest_first(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    for label, due in (
        ("Studio Gym", date(2026, 5, 22)),
        ("Cloud Box", date(2026, 5, 15)),
        ("Next Month", date(2026, 6, 1)),
        ("Yesterday", date(2026, 5, 13)),
    ):
        insert_series(tmp_path, owner, account_id, label=label, next_expected_date=due)

    result = _upcoming(client, owner)

    assert result.through == date(2026, 5, 31)
    assert _labels(result) == ["Cloud Box", "Studio Gym"]


def test_a_charge_due_today_is_still_due(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _setup(client)
    insert_series(tmp_path, owner, account_id, label="Cloud Box", next_expected_date=TODAY)

    assert _labels(_upcoming(client, owner)) == ["Cloud Box"]


def test_on_the_last_day_of_the_month_only_that_days_charges_are_left(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    last_day = date(2026, 2, 28)
    insert_series(tmp_path, owner, account_id, label="Cloud Box", next_expected_date=last_day)
    insert_series(
        tmp_path, owner, account_id, label="Studio Gym", next_expected_date=date(2026, 3, 1)
    )

    result = _upcoming(client, owner, today=last_day)

    assert result.through == last_day
    assert _labels(result) == ["Cloud Box"]


def test_a_weekly_series_is_due_on_every_date_left_in_the_month(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Daily Paper",
        cadence="weekly",
        expected_amount_minor=-500,
        next_expected_date=date(2026, 12, 2),
    )

    result = _upcoming(client, owner, today=date(2026, 12, 1))

    assert [c.due_on for c in result.charges] == [
        date(2026, 12, 2),
        date(2026, 12, 9),
        date(2026, 12, 16),
        date(2026, 12, 23),
        date(2026, 12, 30),
    ]
    assert result.total_minor == -2_500


def test_an_irregular_series_has_no_date_to_be_due_on(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _setup(client)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Odd Jobs",
        cadence="irregular",
        next_expected_date=date(2026, 5, 20),
    )

    result = _upcoming(client, owner)

    assert result.charges == []
    assert result.missed == []
    assert result.total_minor == 0


def test_cancelled_dismissed_and_archived_series_never_show(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    due = date(2026, 5, 20)
    insert_series(tmp_path, owner, account_id, label="Kept", next_expected_date=due)
    insert_series(
        tmp_path, owner, account_id, label="Cancelled", next_expected_date=due, status="cancelled"
    )
    insert_series(
        tmp_path, owner, account_id, label="Dismissed", next_expected_date=due, status="dismissed"
    )
    insert_series(
        tmp_path, owner, account_id, label="Archived", next_expected_date=due, archived=True
    )
    # Long overdue, so it would be missed if it were active.
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Cancelled Late",
        next_expected_date=date(2026, 4, 1),
        status="cancelled",
    )

    result = _upcoming(client, owner)

    assert _labels(result) == ["Kept"]
    assert result.missed == []


def test_a_missed_charge_is_listed_apart_and_left_out_of_the_total(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Cloud Box",
        expected_amount_minor=-1_250,
        next_expected_date=date(2026, 5, 18),
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Studio Gym",
        expected_amount_minor=-2_490,
        next_expected_date=date(2026, 5, 29),
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Late Mag",
        expected_amount_minor=-990,
        next_expected_date=date(2026, 5, 2),
    )

    result = _upcoming(client, owner)

    assert result.total_minor == -3_740
    assert isinstance(result.total_minor, int)
    assert [(c.label, c.expected_on, c.days_late) for c in result.missed] == [
        ("Late Mag", date(2026, 5, 2), 12)
    ]


def test_a_late_charge_that_landed_since_is_not_missed(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _setup(client)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Late Mag",
        expected_amount_minor=-990,
        next_expected_date=date(2026, 5, 2),
    )
    insert_transaction(
        tmp_path,
        account_id,
        booked_date=date(2026, 5, 4),
        amount_minor=-990,
        description_clean="LATE MAG",
    )

    assert _upcoming(client, owner).missed == []


def test_a_recent_price_rise_is_flagged_with_its_signed_step(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Risen",
        expected_amount_minor=-1_190,
        next_expected_date=date(2026, 5, 15),
        price_change_minor=-200,
        price_changed_at=date(2026, 4, 15),
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Cheaper",
        next_expected_date=date(2026, 5, 16),
        price_change_minor=150,
        price_changed_at=date(2026, 4, 16),
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Old Rise",
        next_expected_date=date(2026, 5, 17),
        price_change_minor=-100,
        price_changed_at=date(2025, 11, 17),
    )

    result = _upcoming(client, owner)

    assert [(c.label, c.price_increase_minor) for c in result.charges] == [
        ("Risen", -200),
        ("Cheaper", None),
        ("Old Rise", None),
    ]


def test_another_users_series_never_show(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _setup(client)
    insert_series(tmp_path, owner, account_id, label="Cloud Box", next_expected_date=TODAY)
    other = register(client, "other@example.com")

    assert _upcoming(client, other).charges == []


# --- the endpoint ---------------------------------------------------------------------------


def test_the_endpoint_returns_the_month_left(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _setup(client)
    today = date.today()
    series_id = insert_series(
        tmp_path,
        owner,
        account_id,
        label="Cloud Box",
        expected_amount_minor=-1_250,
        next_expected_date=today,
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Late Mag",
        expected_amount_minor=-990,
        next_expected_date=today - timedelta(days=20),
    )

    response = client.get("/api/v1/recurring/upcoming", headers=owner.headers)

    assert response.status_code == 200, response.json()
    body = response.json()
    assert body["through"] == last_of_month(month_index(today)).isoformat()
    assert body["total_minor"] == -1_250
    assert body["currency"] == "EUR"
    assert body["charges"] == [
        {
            "series_id": series_id,
            "label": "Cloud Box",
            "amount_minor": -1_250,
            "due_on": today.isoformat(),
            "price_increase_minor": None,
            "logo_rule_id": None,
            "logo_updated_at": None,
        }
    ]
    assert [(m["label"], m["amount_minor"], m["days_late"]) for m in body["missed"]] == [
        ("Late Mag", -990, 20)
    ]


def test_a_charge_imported_since_detection_moves_the_series_on_without_a_new_pass(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _setup(client)
    for booked in (date(2026, 1, 15), date(2026, 2, 14), date(2026, 3, 16)):
        insert_transaction(
            tmp_path,
            account_id,
            booked_date=booked,
            amount_minor=-1_499,
            description_clean="PRLV CLOUD BOX",
        )
    detected = client.post("/api/v1/recurring/detect", json={}, headers=owner.headers)
    assert detected.status_code == 200, detected.json()
    insert_transaction(
        tmp_path,
        account_id,
        booked_date=date(2026, 4, 15),
        amount_minor=-1_499,
        description_clean="PRLV CLOUD BOX",
    )
    today = date(2026, 5, 10)

    result = _upcoming(client, owner, today=today)
    pin_today(client, today)
    summary = client.get("/api/v1/recurring/summary", headers=owner.headers).json()

    assert [(c.label, c.due_on, c.amount_minor) for c in result.charges] == [
        ("PRLV CLOUD BOX", date(2026, 5, 15), -1_499)
    ]
    assert result.missed == []
    assert summary["next_charge"]["due_on"] == "2026-05-15"
