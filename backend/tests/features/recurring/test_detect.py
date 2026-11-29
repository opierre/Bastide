"""Detecting recurring charges: POST /recurring/detect, read back through the series endpoints.

What qualifies as a series, how a re-run updates in place, and that no pass ever talks back to
a user who has already had their say about a series.
"""

from datetime import date, timedelta
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.features.imports.models import ImportBatch
from app.features.transactions.models import Transaction
from tests.api import register as _register
from tests.db import open_session

START = date(2026, 1, 15)
MONTHLY_OFFSETS = (0, 30, 60)
ACCOUNT_PAYLOAD = {
    "name": "Compte courant",
    "type": "checking",
    "institution": "BNP Paribas",
    "opening_balance_minor": 100_000,
}


def _create_account(client: TestClient, headers: dict[str, str], name: str = "Compte") -> str:
    payload = {**ACCOUNT_PAYLOAD, "name": name}
    return client.post("/api/v1/accounts", json=payload, headers=headers).json()["id"]


def _insert_subscription(
    tmp_path: Path,
    account_id: str,
    *,
    label: str = "PRLV SEPA NETFLIX.COM",
    amounts: tuple[int, ...] | None = None,
    offsets: tuple[int, ...] = MONTHLY_OFFSETS,
    descriptions: tuple[str, ...] | None = None,
) -> list[str]:
    """Insert one merchant's charges straight into the client's database, as an import would."""
    amounts = amounts if amounts is not None else (-1799,) * len(offsets)
    descriptions = descriptions or tuple(f"{label} REF {offset}0114887" for offset in offsets)
    session = open_session(tmp_path / "test.db")
    batch = ImportBatch(
        user_id="unused",
        account_id=account_id,
        source_format="ofx",
        file_name="test.ofx",
        file_hash=f"hash-{account_id}-{label}-{offsets}",
        period_start=START,
        period_end=START + timedelta(days=max(offsets)),
        transaction_count=len(offsets),
        new_count=len(offsets),
        duplicate_count=0,
        status="success",
    )
    session.add(batch)
    session.flush()
    ids = []
    for offset, amount, description in zip(offsets, amounts, descriptions, strict=True):
        transaction = Transaction(
            account_id=account_id,
            import_batch_id=batch.id,
            booked_date=START + timedelta(days=offset),
            amount_minor=amount,
            currency="EUR",
            description_raw=description,
            description_clean=description,
            categorization_source="uncategorized",
            needs_review=True,
            dedup_hash=f"dedup-{account_id}-{description}-{offset}-{amount}",
        )
        session.add(transaction)
        session.flush()
        ids.append(transaction.id)
    session.commit()
    session.close()
    return ids


def _detect(client: TestClient, headers: dict[str, str], **payload: object) -> dict:
    response = client.post("/api/v1/recurring/detect", json=payload, headers=headers)
    assert response.status_code == 200, response.json()
    return response.json()


def _listed(client: TestClient, headers: dict[str, str], **params: object) -> list[dict]:
    response = client.get("/api/v1/recurring", params=params, headers=headers)
    assert response.status_code == 200, response.json()
    return response.json()


def _only(client: TestClient, headers: dict[str, str], **params: object) -> dict:
    [series] = _listed(client, headers, **params)
    return series


def _links(client: TestClient, headers: dict[str, str], series_id: str) -> set[str]:
    detail = client.get(f"/api/v1/recurring/{series_id}", headers=headers).json()
    return {occurrence["transaction"]["id"] for occurrence in detail["occurrences"]}


def _create_manual(
    client: TestClient,
    headers: dict[str, str],
    account_id: str,
    transaction_ids: list[str],
    *,
    label: str = "Netflix",
    expected_amount_minor: int = -1799,
) -> str:
    """Create a series by hand from ``transaction_ids``, as « Marquer comme récurrent » does."""
    response = client.post(
        "/api/v1/recurring",
        json={
            "label": label,
            "account_id": account_id,
            "cadence": "monthly",
            "expected_amount_minor": expected_amount_minor,
            "transaction_ids": transaction_ids,
        },
        headers=headers,
    )
    assert response.status_code == 201, response.json()
    return str(response.json()["id"])


# --- what qualifies --------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("offsets", "amounts", "cadence"),
    [
        ((0, 30, 60), (-999,) * 3, "monthly"),
        ((0, 7, 14), (-999,) * 3, "weekly"),
        ((0, 91, 182), (-999,) * 3, "quarterly"),
        ((0, 365, 730), (-999,) * 3, "yearly"),
        # Two charges are a coincidence, not a series.
        ((0, 30), (-999,) * 2, None),
        # Regular, but no recognised cadence: fortnightly, twice-yearly.
        ((0, 15, 30), (-999,) * 3, None),
        ((0, 200, 400), (-999,) * 3, None),
        ((0, 30, 75), (-999,) * 3, None),
        # Gaps: ±3 days around a weekly median, ±25 % of a longer one.
        ((0, 7, 17), (-999,) * 3, "weekly"),
        ((0, 7, 18), (-999,) * 3, None),
        ((0, 32, 72), (-999,) * 3, "monthly"),
        ((0, 32, 73), (-999,) * 3, None),
        # Amounts: ±200 minor units around a small charge, ±10 % of a larger one.
        ((0, 30, 60), (-1000, -1000, -1200), "monthly"),
        ((0, 30, 60), (-1201, -1000, -1000), None),
        ((0, 30, 60), (-10_000, -10_000, -11_000), "monthly"),
        ((0, 30, 60), (-11_001, -10_000, -10_000), None),
        # An income is a rhythm, not something the user pays for; a refund is no charge.
        ((0, 30, 60), (250_000,) * 3, None),
        ((0, 30, 60), (-999, 999, -999), None),
    ],
)
def test_detection_finds_a_series_only_in_a_regular_rhythm_of_steady_charges(
    client: TestClient,
    tmp_path: Path,
    offsets: tuple[int, ...],
    amounts: tuple[int, ...],
    cadence: str | None,
) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    _insert_subscription(tmp_path, account_id, offsets=offsets, amounts=amounts)

    result = _detect(client, headers)

    assert result == {"created_count": 1 if cadence else 0, "updated_count": 0}
    assert [series["cadence"] for series in _listed(client, headers)] == (
        [cadence] if cadence else []
    )


def test_a_detected_series_carries_its_charges_and_next_date(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    # The bank varies the label from one month to the next: still one merchant.
    transaction_ids = _insert_subscription(
        tmp_path,
        account_id,
        descriptions=(
            "CB SPOTIFY 15/01 CB4979",
            "CB SPOTIFY 14/02 CB4979",
            "PAIEMENT CB SPOTIFY 16/03 CB4979",
        ),
    )

    assert _detect(client, headers) == {"created_count": 1, "updated_count": 0}

    series = _only(client, headers)
    assert series["account_id"] == account_id
    assert (series["cadence"], series["expected_amount_minor"], series["currency"]) == (
        "monthly",
        -1799,
        "EUR",
    )
    assert series["occurrence_count"] == 3
    assert series["last_seen_date"] == (START + timedelta(days=60)).isoformat()
    assert series["next_expected_date"] == (START + timedelta(days=90)).isoformat()
    assert (series["status"], series["is_manual"]) == ("detected", False)
    assert _links(client, headers, series["id"]) == set(transaction_ids)


def test_each_merchant_and_each_account_is_its_own_series(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    checking = _create_account(client, headers)
    savings = _create_account(client, headers, name="Livret")
    _insert_subscription(tmp_path, checking)
    _insert_subscription(tmp_path, checking, label="PRLV SEPA SPOTIFY", amounts=(-999,) * 3)
    _insert_subscription(tmp_path, savings, amounts=(-1999,) * 3)

    assert _detect(client, headers)["created_count"] == 3
    assert _detect(client, headers, account_id=savings) == {"created_count": 0, "updated_count": 1}
    assert len(_listed(client, headers, account_id=checking)) == 2


def test_a_card_settlement_is_never_taken_for_a_subscription(
    client: TestClient, tmp_path: Path
) -> None:
    # Three near-equal monthly debits, filed as the card's settlement: a transfer, not a charge.
    headers = _register(client)
    account_id = _create_account(client, headers)
    ids = _insert_subscription(tmp_path, account_id, label="PRLV MENSUEL VISA PREMIER")
    categories = client.get("/api/v1/categories", headers=headers).json()
    settlement = next(c for c in categories if c["name"] == "category.finance.card_settlement")
    for transaction_id in ids:
        client.patch(
            f"/api/v1/transactions/{transaction_id}",
            json={"category_id": settlement["id"]},
            headers=headers,
        )

    assert _detect(client, headers) == {"created_count": 0, "updated_count": 0}


# --- re-running -------------------------------------------------------------------------------


def test_re_running_updates_in_place_and_a_new_charge_refreshes_the_series(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    first_ids = _insert_subscription(tmp_path, account_id)
    _detect(client, headers)
    first = _only(client, headers)

    assert _detect(client, headers) == {"created_count": 0, "updated_count": 1}
    assert _only(client, headers) == first
    assert _links(client, headers, first["id"]) == set(first_ids)

    [later] = _insert_subscription(tmp_path, account_id, offsets=(90,), amounts=(-2199,))
    _detect(client, headers)

    series = _only(client, headers)
    assert series["id"] == first["id"]
    assert series["occurrence_count"] == 4
    assert series["next_expected_date"] == (START + timedelta(days=120)).isoformat()
    # €17.99 → €21.99: re-baselined, with the signed step recorded.
    assert series["expected_amount_minor"] == -2199
    assert series["price_change_minor"] == -400
    assert series["price_changed_at"] == (START + timedelta(days=90)).isoformat()
    assert _links(client, headers, first["id"]) == {*first_ids, later}


# --- user intent is sacred -------------------------------------------------------------------


def test_what_the_user_edited_survives_re_detection(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    _insert_subscription(tmp_path, account_id)
    _detect(client, headers)
    category_id = client.post(
        "/api/v1/categories",
        json={"name": "Abonnements", "kind": "expense", "icon": "tv", "color": "cat3"},
        headers=headers,
    ).json()["id"]
    series_id = _only(client, headers)["id"]
    client.patch(
        f"/api/v1/recurring/{series_id}",
        json={"label": "Netflix", "category_id": category_id},
        headers=headers,
    )

    _detect(client, headers)

    series = _only(client, headers)
    assert (series["label"], series["category_id"]) == ("Netflix", category_id)


@pytest.mark.parametrize("ruling", ["dismissed", "cancelled", "archived"])
def test_a_series_the_user_ruled_out_is_left_alone(
    client: TestClient, tmp_path: Path, ruling: str
) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    _insert_subscription(tmp_path, account_id)
    _detect(client, headers)
    series_id = _only(client, headers)["id"]
    url = f"/api/v1/recurring/{series_id}"
    if ruling == "dismissed":
        assert client.delete(url, headers=headers).status_code == 204
    elif ruling == "cancelled":
        client.patch(url, json={"status": "confirmed"}, headers=headers)
        client.patch(url, json={"status": "cancelled"}, headers=headers)
    else:
        assert client.post(f"{url}/archive", headers=headers).status_code == 200
    _insert_subscription(tmp_path, account_id, offsets=(90,))

    # Never resurrected, refreshed or recreated.
    assert _detect(client, headers) == {"created_count": 0, "updated_count": 0}
    detail = client.get(url, headers=headers).json()
    assert detail["occurrence_count"] == 3
    # Dismissed and cancelled rows stay listed (dimmed); an archived one leaves the list.
    assert len(_listed(client, headers)) == (0 if ruling == "archived" else 1)

    if ruling == "archived":
        client.post(f"{url}/unarchive", headers=headers)
        assert _detect(client, headers) == {"created_count": 0, "updated_count": 1}
        assert _only(client, headers)["occurrence_count"] == 4


def test_a_manual_series_picks_up_its_next_charges_but_keeps_what_the_user_declared(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    # Two routes for one subscription, plus a one-off far off in date and amount, all ticked.
    ticked = [
        *_insert_subscription(tmp_path, account_id, offsets=(0, 30)),
        *_insert_subscription(
            tmp_path, account_id, label="PAYPAL *NETFLIX", offsets=(45,), amounts=(-5000,)
        ),
    ]
    series_id = _create_manual(client, headers, account_id, ticked, expected_amount_minor=-1500)
    [later] = _insert_subscription(tmp_path, account_id, offsets=(60,))
    [alias] = _insert_subscription(tmp_path, account_id, label="PAYPAL *NETFLIX", offsets=(90,))

    assert _detect(client, headers) == {"created_count": 0, "updated_count": 1}

    series = _only(client, headers)
    assert series["id"] == series_id
    assert series["occurrence_count"] == 5
    assert series["last_seen_date"] == (START + timedelta(days=90)).isoformat()
    # What the user declared is theirs.
    assert (series["is_manual"], series["label"], series["cadence"]) == (True, "Netflix", "monthly")
    assert series["expected_amount_minor"] == -1500
    assert _links(client, headers, series_id) == {*ticked, later, alias}

    # A second pass changes nothing more.
    _detect(client, headers)
    assert _only(client, headers) == series


def test_a_price_change_on_a_manual_series_is_recorded_not_applied(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = _create_account(client, headers)
    ticked = _insert_subscription(tmp_path, account_id, offsets=(0, 30))
    _create_manual(client, headers, account_id, ticked)
    _insert_subscription(tmp_path, account_id, offsets=(60,), amounts=(-2199,))

    _detect(client, headers)

    series = _only(client, headers)
    assert (series["price_change_minor"], series["expected_amount_minor"]) == (-400, -1799)
    assert series["price_changed_at"] == (START + timedelta(days=60)).isoformat()


# --- scoping ---------------------------------------------------------------------------------


def test_detection_keeps_to_the_users_own_accounts(client: TestClient, tmp_path: Path) -> None:
    amelie = _register(client, "amelie@example.com")
    bruno = _register(client, "bruno@example.com")
    brunos_account = _create_account(client, bruno)
    _insert_subscription(tmp_path, brunos_account)

    assert _detect(client, amelie) == {"created_count": 0, "updated_count": 0}
    response = client.post(
        "/api/v1/recurring/detect", json={"account_id": brunos_account}, headers=amelie
    )
    assert response.status_code == 404
    assert _listed(client, bruno) == []
