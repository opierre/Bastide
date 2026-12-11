"""Tests for the subscriptions summary: the monthly burden, the counts, and the read-time signals.

The burden is asserted against the set the panel actually draws
(`docs/design/10-subscriptions.md`, frame ①), because the three summary cards print one figure
each and the whole point of computing them server-side is that they cannot disagree.

"""

from datetime import date, timedelta
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.features.recurring.schemas import RecurringSummary
from tests.api import RegisteredUser as Owner
from tests.api import pin_today
from tests.api import register_user as register
from tests.factories import insert_transaction
from tests.features.recurring.factories import (
    create_account,
    insert_series,
)

#: The day frame ① is drawn on: Netflix is due « demain », Basic-Fit is « 9 jours de retard ».
TODAY = date(2026, 5, 14)


def _summary(client: TestClient, owner: Owner, today: date = TODAY) -> RecurringSummary:
    """Read the summary through its endpoint, on a pinned ``today``."""
    pin_today(client, today)
    response = client.get("/api/v1/recurring/summary", headers=owner.headers)
    assert response.status_code == 200, response.json()
    return RecurringSummary.model_validate(response.json())


def _drawn_panel(client: TestClient, tmp_path: Path) -> tuple[Owner, str]:
    """The eight series of frame ①, plus one dismissed series that must count nowhere."""
    owner = register(client)
    account_id = create_account(client, owner)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Netflix",
        expected_amount_minor=-1549,
        next_expected_date=date(2026, 5, 15),
        price_change_minor=-200,
        price_changed_at=date(2026, 4, 15),
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Spotify Famille",
        expected_amount_minor=-1799,
        next_expected_date=date(2026, 5, 22),
        status="confirmed",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Free Mobile",
        expected_amount_minor=-1999,
        next_expected_date=date(2026, 6, 4),
        status="confirmed",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="EDF",
        expected_amount_minor=-8900,
        next_expected_date=date(2026, 6, 8),
        status="confirmed",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Basic-Fit",
        expected_amount_minor=-2999,
        next_expected_date=date(2026, 5, 5),
        status="confirmed",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Adobe Creative Cloud",
        cadence="quarterly",
        expected_amount_minor=-7199,
        next_expected_date=date(2026, 8, 2),
        status="confirmed",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="MAIF Habitation",
        cadence="yearly",
        expected_amount_minor=-18744,
        next_expected_date=date(2026, 11, 21),
        status="confirmed",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Canal+",
        expected_amount_minor=-2499,
        next_expected_date=date(2026, 4, 18),
        status="cancelled",
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Deezer",
        expected_amount_minor=-1099,
        next_expected_date=date(2026, 5, 20),
        status="dismissed",
    )
    return owner, account_id


# --- the drawn panel ------------------------------------------------------------------------


def test_the_summary_matches_the_set_the_panel_draws(client: TestClient, tmp_path: Path) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    summary = _summary(client, owner)

    # « 212,08 € », signed as an outflow.
    assert summary.monthly_total_minor == -21208
    assert summary.active_count == 7
    assert summary.cadence_counts == {
        "weekly": 0,
        "monthly": 5,
        "quarterly": 1,
        "yearly": 1,
        "irregular": 0,
    }
    assert summary.currency == "EUR"


def test_next_charge_is_the_soonest_one_ahead(client: TestClient, tmp_path: Path) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    next_charge = _summary(client, owner).next_charge

    # « Netflix — demain · 15,49 € · 15/05/2026 ».
    assert next_charge is not None
    assert next_charge.label == "Netflix"
    assert next_charge.amount_minor == -1549
    assert next_charge.due_on == date(2026, 5, 15)


def test_next_charge_is_null_when_no_active_series_expects_one(
    client: TestClient, tmp_path: Path
) -> None:
    owner = register(client)
    account_id = create_account(client, owner)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Canal+",
        next_expected_date=date(2026, 4, 18),
        status="cancelled",
    )

    assert _summary(client, owner).next_charge is None


def test_a_cancelled_series_is_excluded_from_the_burden_but_still_listed(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _drawn_panel(client, tmp_path)

    before = _summary(client, owner)

    # It is still listed — the panel dims the row rather than hiding it.
    listed = client.get("/api/v1/recurring", headers=owner.headers).json()
    assert "Canal+" in {series["label"] for series in listed}
    # …and its 24,99 € never entered the 212,08 €.
    assert before.monthly_total_minor == -21208
    assert before.active_count == 7


def test_a_dismissed_series_counts_nowhere(client: TestClient, tmp_path: Path) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    summary = _summary(client, owner)

    # Eight series are drawn: the cancelled one and the dismissed one leave seven active.
    assert summary.active_count == 7
    assert sum(summary.cadence_counts.values()) == summary.active_count


def test_an_archived_series_counts_nowhere(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _drawn_panel(client, tmp_path)
    before = _summary(client, owner)
    # Overdue, recently pricier and due tomorrow: it would show in every signal if it counted.
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Gymfit Club",
        expected_amount_minor=-2990,
        next_expected_date=TODAY - timedelta(days=40),
        price_change_minor=-500,
        price_changed_at=TODAY - timedelta(days=10),
        archived=True,
    )
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Lecture Plus",
        status="cancelled",
        next_expected_date=TODAY + timedelta(days=1),
        archived=True,
    )

    assert _summary(client, owner) == before


def test_an_irregular_series_is_counted_but_carries_no_burden_or_dates(
    client: TestClient, tmp_path: Path
) -> None:
    owner = register(client)
    account_id = create_account(client, owner)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Assurance scolaire",
        cadence="irregular",
        expected_amount_minor=-4500,
        next_expected_date=date(2026, 1, 1),
        is_manual=True,
        occurrence_count=2,
    )

    summary = _summary(client, owner)

    assert summary.active_count == 1
    assert summary.cadence_counts["irregular"] == 1
    # No period to normalise from, and a placeholder date is not an expectation to miss.
    assert summary.monthly_total_minor == 0
    assert summary.next_charge is None
    assert summary.missed == []


def test_the_summary_is_scoped_to_its_user(client: TestClient, tmp_path: Path) -> None:
    owner, _ = _drawn_panel(client, tmp_path)
    other = register(client, email="bruno@example.com")

    summary = _summary(client, other)

    assert summary.monthly_total_minor == 0
    assert summary.active_count == 0
    assert summary.next_charge is None


# --- missed charges -------------------------------------------------------------------------


def test_a_missed_charge_appears_past_the_tolerance_and_reports_its_lateness(
    client: TestClient, tmp_path: Path
) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    missed = _summary(client, owner).missed

    # « Prélèvement manquant · 9 jours de retard », for the charge expected on 05/05/2026.
    assert len(missed) == 1
    assert missed[0].expected_on == date(2026, 5, 5)
    assert missed[0].days_late == 9


def test_a_charge_inside_the_cadence_tolerance_is_not_missed(
    client: TestClient, tmp_path: Path
) -> None:
    owner = register(client)
    account_id = create_account(client, owner)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Basic-Fit",
        expected_amount_minor=-2999,
        next_expected_date=date(2026, 5, 5),
        status="confirmed",
    )

    # A monthly series tolerates ±25 % of 30 days: seven days late is a weekend, not a miss.
    assert _summary(client, owner, today=date(2026, 5, 12)).missed == []
    assert len(_summary(client, owner, today=date(2026, 5, 13)).missed) == 1


@pytest.mark.parametrize(
    ("old", "new", "period_days"), [("irregular", "monthly", 30), ("monthly", "yearly", 365)]
)
def test_changing_the_cadence_dates_the_next_charge_on_the_new_rhythm(
    client: TestClient, tmp_path: Path, old: str, new: str, period_days: int
) -> None:
    owner = register(client)
    account_id = create_account(client, owner)
    last_charge = date(2026, 1, 15)
    period_before = 30 if old == "monthly" else 0
    series_id = insert_series(
        tmp_path,
        owner,
        account_id,
        label="Salle Lumen",
        cadence=old,
        next_expected_date=last_charge + timedelta(days=period_before),
        status="confirmed",
        is_manual=True,
        occurrence_count=1,
    )

    response = client.patch(
        f"/api/v1/recurring/{series_id}", json={"cadence": new}, headers=owner.headers
    )

    assert response.status_code == 200, response.json()
    assert response.json()["next_expected_date"] == str(last_charge + timedelta(days=period_days))
    assert _summary(client, owner, today=last_charge + timedelta(days=10)).missed == []


def test_a_missed_charge_disappears_once_its_transaction_is_imported(
    client: TestClient, tmp_path: Path
) -> None:
    owner, account_id = _drawn_panel(client, tmp_path)
    assert len(_summary(client, owner).missed) == 1

    insert_transaction(
        tmp_path,
        account_id,
        booked_date=date(2026, 5, 6),
        amount_minor=-2999,
        description_clean="PRLV SEPA BASIC-FIT",
    )

    assert _summary(client, owner).missed == []


def test_an_inflow_never_clears_a_missed_charge(client: TestClient, tmp_path: Path) -> None:
    owner, account_id = _drawn_panel(client, tmp_path)
    insert_transaction(
        tmp_path,
        account_id,
        booked_date=date(2026, 5, 6),
        amount_minor=2999,
        description_clean="PRLV SEPA BASIC-FIT",
    )

    assert len(_summary(client, owner).missed) == 1


def test_a_cancelled_series_is_never_reported_missed(client: TestClient, tmp_path: Path) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    missed = _summary(client, owner).missed

    # Canal+ is long past its next expected date; it was cancelled, not forgotten.
    assert [entry.expected_on for entry in missed] == [date(2026, 5, 5)]


# --- price increases ------------------------------------------------------------------------


def test_a_recent_increase_is_reported_with_its_signed_delta(
    client: TestClient, tmp_path: Path
) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    increases = _summary(client, owner).price_increases

    # « Augmentation · 13,49 € → 15,49 € »: on an outflow, a rise is a negative step.
    assert len(increases) == 1
    assert increases[0].delta_minor == -200
    assert increases[0].changed_at == date(2026, 4, 15)


def test_a_price_drop_is_not_an_increase(client: TestClient, tmp_path: Path) -> None:
    owner = register(client)
    account_id = create_account(client, owner)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Spotify Famille",
        expected_amount_minor=-1599,
        next_expected_date=date(2026, 5, 22),
        price_change_minor=200,
        price_changed_at=date(2026, 4, 22),
    )

    assert _summary(client, owner).price_increases == []


def test_an_increase_older_than_the_window_is_no_longer_news(
    client: TestClient, tmp_path: Path
) -> None:
    owner = register(client)
    account_id = create_account(client, owner)
    insert_series(
        tmp_path,
        owner,
        account_id,
        label="Netflix",
        expected_amount_minor=-1549,
        next_expected_date=date(2026, 5, 15),
        price_change_minor=-200,
        price_changed_at=TODAY - timedelta(days=91),
    )

    assert _summary(client, owner).price_increases == []
    assert len(_summary(client, owner, today=TODAY - timedelta(days=1)).price_increases) == 1


# --- the endpoint ---------------------------------------------------------------------------


def test_the_endpoint_returns_the_burden_and_the_counts(client: TestClient, tmp_path: Path) -> None:
    owner, _ = _drawn_panel(client, tmp_path)

    response = client.get("/api/v1/recurring/summary", headers=owner.headers)

    assert response.status_code == 200, response.json()
    body = response.json()
    assert body["monthly_total_minor"] == -21208
    assert body["active_count"] == 7
    assert body["cadence_counts"]["monthly"] == 5
    assert body["currency"] == "EUR"
