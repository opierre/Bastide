"""Detecting recurring charges: POST /recurring/detect, read back through the series endpoints.

What qualifies as a series, how a re-run updates in place, and that no pass ever talks back to
a user who has already had their say about a series.
"""

from datetime import date, timedelta
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import event
from sqlalchemy.engine import Engine

from tests.api import register as _register
from tests.factories import create_account, insert_transaction

START = date(2026, 1, 15)
MONTHLY_OFFSETS = (0, 30, 60)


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
    return [
        insert_transaction(
            tmp_path,
            account_id,
            booked_date=START + timedelta(days=offset),
            amount_minor=amount,
            description_clean=description,
        )
        for offset, amount, description in zip(offsets, amounts, descriptions, strict=True)
    ]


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


def _occurrence_count(client: TestClient, headers: dict[str, str], series_id: str) -> int:
    return len(_links(client, headers, series_id))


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
    account_id = create_account(client, headers)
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
    account_id = create_account(client, headers)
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
    assert series["last_seen_date"] == (START + timedelta(days=60)).isoformat()
    assert series["next_expected_date"] == (START + timedelta(days=90)).isoformat()
    assert (series["status"], series["is_manual"]) == ("detected", False)
    assert _links(client, headers, series["id"]) == set(transaction_ids)


def test_each_merchant_and_each_account_is_its_own_series(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    checking = create_account(client, headers)
    savings = create_account(client, headers, name="Livret")
    _insert_subscription(tmp_path, checking)
    _insert_subscription(tmp_path, checking, label="PRLV SEPA SPOTIFY", amounts=(-999,) * 3)
    _insert_subscription(tmp_path, savings, amounts=(-1999,) * 3)

    assert _detect(client, headers)["created_count"] == 3
    assert _detect(client, headers, account_id=savings) == {"created_count": 0, "updated_count": 1}
    assert len(_listed(client, headers, account_id=checking)) == 2


# --- re-running -------------------------------------------------------------------------------


def test_re_running_updates_in_place_and_a_new_charge_refreshes_the_series(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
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
    assert series["next_expected_date"] == (START + timedelta(days=120)).isoformat()
    # €17.99 → €21.99: re-baselined, with the signed step recorded.
    assert series["expected_amount_minor"] == -2199
    assert series["price_change_minor"] == -400
    assert series["price_changed_at"] == (START + timedelta(days=90)).isoformat()
    assert _links(client, headers, first["id"]) == {*first_ids, later}


def test_several_charges_at_a_new_price_still_make_one_series(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _insert_subscription(
        tmp_path,
        account_id,
        offsets=(0, 30, 60, 90, 120, 150),
        amounts=(-1000,) * 4 + (-1500,) * 2,
    )

    _detect(client, headers)

    series = _only(client, headers)
    assert series["expected_amount_minor"] == -1500
    assert series["price_change_minor"] == -500
    assert series["price_changed_at"] == (START + timedelta(days=120)).isoformat()


def test_a_second_charge_at_the_new_price_keeps_refreshing_the_series(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _insert_subscription(
        tmp_path, account_id, offsets=(0, 30, 60, 90, 120), amounts=(-1000,) * 4 + (-1500,)
    )
    _detect(client, headers)

    _insert_subscription(tmp_path, account_id, offsets=(150,), amounts=(-1500,))
    _detect(client, headers)

    series = _only(client, headers)
    assert series["last_seen_date"] == (START + timedelta(days=150)).isoformat()
    assert series["next_expected_date"] == (START + timedelta(days=180)).isoformat()
    assert series["price_changed_at"] == (START + timedelta(days=120)).isoformat()


# --- user intent is sacred -------------------------------------------------------------------


def test_what_the_user_edited_survives_re_detection(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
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


def test_the_amount_and_cadence_the_user_set_survive_re_detection(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _insert_subscription(tmp_path, account_id, amounts=(-1000,) * 3)
    _detect(client, headers)
    series_id = _only(client, headers)["id"]
    patched = client.patch(
        f"/api/v1/recurring/{series_id}",
        json={"expected_amount_minor": -1299, "cadence": "quarterly"},
        headers=headers,
    )
    assert patched.status_code == 200, patched.json()

    _detect(client, headers)
    [later] = _insert_subscription(tmp_path, account_id, offsets=(90,), amounts=(-1000,))
    _detect(client, headers)

    series = _only(client, headers)
    assert (series["expected_amount_minor"], series["cadence"]) == (-1299, "quarterly")
    # The observations still follow the ledger.
    assert series["last_seen_date"] == (START + timedelta(days=90)).isoformat()
    assert later in _links(client, headers, series_id)
    assert len(_links(client, headers, series_id)) == 4


def test_a_pinned_amount_and_cadence_are_handed_back_to_detection(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _insert_subscription(tmp_path, account_id, amounts=(-1000,) * 3)
    _detect(client, headers)
    series_id = _only(client, headers)["id"]
    pinned = client.patch(
        f"/api/v1/recurring/{series_id}",
        json={"expected_amount_minor": -1299, "cadence": "quarterly"},
        headers=headers,
    ).json()
    assert (pinned["amount_set_by_user"], pinned["cadence_set_by_user"]) == (True, True)

    released = client.patch(
        f"/api/v1/recurring/{series_id}",
        json={"amount_set_by_user": False, "cadence_set_by_user": False},
        headers=headers,
    )

    assert released.status_code == 200, released.json()
    series = released.json()
    assert (series["amount_set_by_user"], series["cadence_set_by_user"]) == (False, False)
    assert (series["expected_amount_minor"], series["cadence"]) == (-1000, "monthly")


def test_a_value_cannot_be_pinned_through_its_flag(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _insert_subscription(tmp_path, account_id)
    _detect(client, headers)
    series_id = _only(client, headers)["id"]

    response = client.patch(
        f"/api/v1/recurring/{series_id}", json={"amount_set_by_user": True}, headers=headers
    )

    assert response.status_code == 422


def test_saving_the_detected_values_unchanged_leaves_them_to_detection(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _insert_subscription(tmp_path, account_id)
    _detect(client, headers)
    series_id = _only(client, headers)["id"]
    # The series form sends both fields on every save, a label-only edit included.
    client.patch(
        f"/api/v1/recurring/{series_id}",
        json={"label": "Netflix", "expected_amount_minor": -1799, "cadence": "monthly"},
        headers=headers,
    )

    _insert_subscription(tmp_path, account_id, offsets=(90,), amounts=(-2199,))
    _detect(client, headers)

    assert _only(client, headers)["expected_amount_minor"] == -2199


@pytest.mark.parametrize("ruling", ["dismissed", "cancelled", "archived"])
def test_a_series_the_user_ruled_out_is_left_alone(
    client: TestClient, tmp_path: Path, ruling: str
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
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
    assert _occurrence_count(client, headers, series_id) == 3
    # Dismissed and cancelled rows stay listed (dimmed); an archived one leaves the list.
    assert len(_listed(client, headers)) == (0 if ruling == "archived" else 1)

    if ruling == "archived":
        client.post(f"{url}/unarchive", headers=headers)
        assert _detect(client, headers) == {"created_count": 0, "updated_count": 1}
        assert _occurrence_count(client, headers, series_id) == 4


def test_a_manual_series_picks_up_its_next_charges_but_keeps_what_the_user_declared(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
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
    assert _occurrence_count(client, headers, series_id) == 5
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
    account_id = create_account(client, headers)
    ticked = _insert_subscription(tmp_path, account_id, offsets=(0, 30))
    _create_manual(client, headers, account_id, ticked)
    _insert_subscription(tmp_path, account_id, offsets=(60,), amounts=(-2199,))

    _detect(client, headers)

    series = _only(client, headers)
    assert (series["price_change_minor"], series["expected_amount_minor"]) == (-400, -1799)
    assert series["price_changed_at"] == (START + timedelta(days=60)).isoformat()


def test_detection_queries_do_not_grow_with_the_number_of_manual_series(
    client: TestClient, tmp_path: Path
) -> None:
    def statements_to_extend(email: str, merchants: list[str]) -> int:
        headers = _register(client, email)
        account_id = create_account(client, headers)
        for merchant in merchants:
            ticked = _insert_subscription(tmp_path, account_id, label=merchant, offsets=(0, 30))
            _create_manual(client, headers, account_id, ticked, label=merchant)
            _insert_subscription(tmp_path, account_id, label=merchant, offsets=(60,))

        statements: list[str] = []

        def count(*args: object) -> None:
            statements.append(str(args[2]))

        event.listen(Engine, "before_cursor_execute", count)
        try:
            result = _detect(client, headers)
        finally:
            event.remove(Engine, "before_cursor_execute", count)
        assert result == {"created_count": 0, "updated_count": len(merchants)}
        return len(statements)

    one = statements_to_extend("amelie@example.com", ["PRLV SEPA SALLE ORION"])
    four = statements_to_extend(
        "bruno@example.com",
        ["PRLV SEPA SALLE ORION", "PRLV MEDIATHEQUE LUMEN", "CB KIOSQUE ZEPHYR", "PRLV VELO CYAN"],
    )

    assert four == one


# --- scoping ---------------------------------------------------------------------------------


def test_detection_keeps_to_the_users_own_accounts(client: TestClient, tmp_path: Path) -> None:
    amelie = _register(client, "amelie@example.com")
    bruno = _register(client, "bruno@example.com")
    brunos_account = create_account(client, bruno)
    _insert_subscription(tmp_path, brunos_account)

    assert _detect(client, amelie) == {"created_count": 0, "updated_count": 0}
    response = client.post(
        "/api/v1/recurring/detect", json={"account_id": brunos_account}, headers=amelie
    )
    assert response.status_code == 404
    assert _listed(client, bruno) == []
