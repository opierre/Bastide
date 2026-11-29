"""Tests for the transaction list/detail endpoints and the user category override."""

from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.features.accounts.models import Account
from app.features.imports.models import ImportBatch
from app.features.transactions.models import Transaction
from tests.api import register_user
from tests.db import open_session
from tests.features.recurring.factories import insert_series, link_occurrence

ACCOUNT_PAYLOAD = {
    "name": "Compte courant",
    "type": "checking",
    "institution": "BNP Paribas",
    "opening_balance_minor": 100_000,
}

CATEGORY_PAYLOAD = {
    "name": "Courses",
    "kind": "expense",
    "icon": "shopping_cart",
    "color": "cat3",
}

_counter = 0


def _next_unique() -> int:
    global _counter
    _counter += 1
    return _counter


def _register(client: TestClient, email: str = "amelie@example.com") -> tuple[dict[str, str], str]:
    user = register_user(client, email)
    return user.headers, user.user_id


def _create_account(client: TestClient, headers: dict[str, str], **overrides: object) -> str:
    response = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, **overrides}, headers=headers
    )
    return response.json()["id"]


def _create_category(client: TestClient, headers: dict[str, str], **overrides: object) -> str:
    response = client.post(
        "/api/v1/categories", json={**CATEGORY_PAYLOAD, **overrides}, headers=headers
    )
    return response.json()["id"]


def _insert_transaction(
    tmp_path: Path,
    account_id: str,
    *,
    booked_date: date = date(2026, 1, 15),
    description_clean: str = "PAIEMENT CARREFOUR MARKET",
    merchant: str | None = None,
    amount_minor: int = -1000,
    category_id: str | None = None,
    categorization_source: str = "uncategorized",
    needs_review: bool = True,
) -> str:
    """Insert a transaction straight into the client's SQLite file (no import pipeline here)."""
    session = open_session(tmp_path / "test.db")
    unique = f"{_next_unique()}-{description_clean}-{amount_minor}-{booked_date.isoformat()}"
    batch = ImportBatch(
        user_id=_account_user_id(session, account_id),
        account_id=account_id,
        source_format="ofx",
        file_name="test.ofx",
        file_hash=f"hash-{unique}",
        period_start=booked_date,
        period_end=booked_date,
        transaction_count=1,
        new_count=1,
        duplicate_count=0,
        status="success",
    )
    session.add(batch)
    session.flush()
    transaction = Transaction(
        account_id=account_id,
        import_batch_id=batch.id,
        booked_date=booked_date,
        amount_minor=amount_minor,
        currency="EUR",
        description_raw=description_clean,
        description_clean=description_clean,
        merchant=merchant,
        category_id=category_id,
        categorization_source=categorization_source,
        needs_review=needs_review,
        dedup_hash=f"dedup-{unique}",
    )
    session.add(transaction)
    session.commit()
    transaction_id = transaction.id
    session.close()
    return transaction_id


def _batch_id(tmp_path: Path, transaction_id: str) -> str:
    """The import batch that added a transaction."""
    session = open_session(tmp_path / "test.db")
    transaction = session.get(Transaction, transaction_id)
    assert transaction is not None
    batch_id = transaction.import_batch_id
    session.close()
    return batch_id


def _account_user_id(session: Session, account_id: str) -> str:
    account = session.get(Account, account_id)
    assert account is not None
    return account.user_id


# --- list ------------------------------------------------------------------------------------


@pytest.fixture
def ledger(client: TestClient, tmp_path: Path) -> dict[str, str]:
    """A small ledger across two accounts, plus a row of another user's."""
    headers, _ = _register(client)
    ids = {"checking": _create_account(client, headers)}
    ids["savings"] = _create_account(client, headers, name="Livret A")
    ids["courses"] = _create_category(client, headers)
    ids["maison"] = _create_category(client, headers, name="Maison")
    ids["travaux"] = _create_category(client, headers, name="Travaux", parent_id=ids["maison"])
    ids["market"] = _insert_transaction(
        tmp_path,
        ids["checking"],
        description_clean="PAIEMENT CARREFOUR MARKET",
        category_id=ids["courses"],
        categorization_source="user",
        needs_review=False,
    )
    ids["drive"] = _insert_transaction(
        tmp_path, ids["checking"], description_clean="PAIEMENT CARREFOUR DRIVE", amount_minor=-4_250
    )
    ids["salary"] = _insert_transaction(
        tmp_path,
        ids["checking"],
        description_clean="VIREMENT SALAIRE",
        merchant="ACME Corp",
        booked_date=date(2026, 2, 5),
        amount_minor=250_000,
        categorization_source="user",
        needs_review=False,
    )
    ids["works"] = _insert_transaction(
        tmp_path,
        ids["checking"],
        description_clean="BRICOLAGE",
        category_id=ids["travaux"],
        amount_minor=-1_890,
        categorization_source="user",
        needs_review=False,
    )
    ids["house"] = _insert_transaction(
        tmp_path,
        ids["savings"],
        description_clean="ASSURANCE HABITATION",
        category_id=ids["maison"],
        amount_minor=-500,
        categorization_source="user",
        needs_review=False,
    )
    other_headers, _ = _register(client, "bruno@example.com")
    ids["foreign"] = _insert_transaction(tmp_path, _create_account(client, other_headers))
    return {**ids, "token": headers["Authorization"]}


@pytest.mark.parametrize(
    ("params", "expected"),
    [
        ({}, {"market", "drive", "salary", "works", "house"}),
        ({"account_id": "savings"}, {"house"}),
        ({"from": "2026-02-01", "to": "2026-02-28"}, {"salary"}),
        ({"category_id": "courses"}, {"market"}),
        # A main category takes in its subcategories; a subcategory only itself.
        ({"category_id": "maison"}, {"house", "works"}),
        ({"category_id": "travaux"}, {"works"}),
        ({"needs_review": "true"}, {"drive"}),
        # The search reads the label and the merchant, case-insensitively.
        ({"q": "carrefour"}, {"market", "drive"}),
        ({"q": "acme"}, {"salary"}),
        ({"q": "carrefour", "category_id": "courses"}, {"market"}),
        ({"import_batch_id": "market"}, {"market"}),
        # Another user's batch filters to nothing, never to their rows.
        ({"import_batch_id": "foreign"}, set()),
    ],
)
def test_the_list_narrows_by_every_filter(
    client: TestClient,
    tmp_path: Path,
    ledger: dict[str, str],
    params: dict[str, str],
    expected: set[str],
) -> None:
    resolved = {key: ledger.get(value, value) for key, value in params.items()}
    if "import_batch_id" in resolved:
        resolved["import_batch_id"] = _batch_id(tmp_path, resolved["import_batch_id"])
    headers = {"Authorization": ledger["token"]}

    response = client.get("/api/v1/transactions", params=resolved, headers=headers)

    assert response.status_code == 200
    listed = {item["id"] for item in response.json()["items"]}
    assert {name for name, value in ledger.items() if value in listed} == expected
    assert response.json()["total"] == len(expected)


def test_the_list_reports_the_net_of_every_matching_row(
    client: TestClient, ledger: dict[str, str]
) -> None:
    body = client.get("/api/v1/transactions", headers={"Authorization": ledger["token"]}).json()

    assert body["net_minor"] == -1000 - 4_250 + 250_000 - 1_890 - 500


def test_list_pagination_is_stable_and_bounded(client: TestClient, tmp_path: Path) -> None:
    headers, _ = _register(client)
    account_id = _create_account(client, headers)
    for i in range(60):
        _insert_transaction(
            tmp_path, account_id, description_clean=f"TX {i}", booked_date=date(2026, 1, 1)
        )

    page_1 = client.get("/api/v1/transactions", headers=headers).json()
    page_2 = client.get("/api/v1/transactions", params={"page": 2}, headers=headers).json()

    assert page_1["total"] == 60
    assert len(page_1["items"]) == page_1["page_size"] <= 50
    assert len(page_2["items"]) == 60 - page_1["page_size"]
    assert {i["id"] for i in page_1["items"]}.isdisjoint({i["id"] for i in page_2["items"]})


# --- detail and edits ---------------------------------------------------------------------------


def test_another_users_or_a_missing_transaction_is_a_404(
    client: TestClient, tmp_path: Path
) -> None:
    owner, _ = _register(client, "amelie@example.com")
    transaction_id = _insert_transaction(tmp_path, _create_account(client, owner))
    stranger, _ = _register(client, "bruno@example.com")
    category_id = _create_category(client, stranger)
    url = f"/api/v1/transactions/{transaction_id}"

    for response in (
        client.get(url, headers=stranger),
        client.get(f"{url}/context", headers=stranger),
        client.patch(url, json={"category_id": category_id}, headers=stranger),
        client.get("/api/v1/transactions/does-not-exist", headers=owner),
    ):
        assert response.status_code == 404
        assert response.json()["error"]["code"] == "TRANSACTION_NOT_FOUND"


def test_filing_a_transaction_by_hand(client: TestClient, tmp_path: Path) -> None:
    user = register_user(client, "amelie@example.com")
    headers = user.headers
    account_id = _create_account(client, headers)
    category_id = _create_category(client, headers)
    transaction_id = _insert_transaction(tmp_path, account_id, description_clean="STREAMCO")
    series_id = insert_series(
        tmp_path, user, account_id, label="STREAMCO", next_expected_date=date(2026, 2, 15)
    )
    link_occurrence(tmp_path, series_id, transaction_id)
    url = f"/api/v1/transactions/{transaction_id}"

    response = client.patch(
        url,
        json={"category_id": category_id, "description_clean": "Stream Co", "merchant": "StreamCo"},
        headers=headers,
    )

    assert response.status_code == 200
    body = response.json()
    assert body["category"]["id"] == category_id
    assert (body["categorization_source"], body["needs_review"]) == ("user", False)
    assert (body["description_clean"], body["merchant"]) == ("Stream Co", "StreamCo")
    # Refiling a charge never makes it forget its series.
    assert body["recurring_series_id"] == series_id
    assert client.get(url, headers=headers).json()["category"]["id"] == category_id

    # A system category is the user's to pick too.
    categories = client.get("/api/v1/categories", headers=headers).json()
    system = next(c for c in categories if c["is_system"])
    refiled = client.patch(url, json={"category_id": system["id"]}, headers=headers)
    assert refiled.json()["category"]["id"] == system["id"]


def test_a_category_filed_by_hand_is_never_overridden_by_a_rule(
    client: TestClient, tmp_path: Path
) -> None:
    headers, _ = _register(client)
    account_id = _create_account(client, headers)
    rule_category_id = _create_category(client, headers, name="Auto-cat")
    user_category_id = _create_category(client, headers, name="User pick")
    client.post("/api/v1/rules", json=_rule_payload(rule_category_id), headers=headers)
    transaction_id = _insert_transaction(tmp_path, account_id, description_clean="CARREFOUR")
    client.patch(
        f"/api/v1/transactions/{transaction_id}",
        json={"category_id": user_category_id},
        headers=headers,
    )

    response = client.post("/api/v1/rules/apply", json={}, headers=headers)

    assert response.json()["recategorized_count"] == 0
    transaction = client.get(f"/api/v1/transactions/{transaction_id}", headers=headers).json()
    assert transaction["category"]["id"] == user_category_id
    assert transaction["categorization_source"] == "user"


def test_another_users_category_cannot_be_filed(client: TestClient, tmp_path: Path) -> None:
    headers_a, _ = _register(client, "amelie@example.com")
    transaction_id = _insert_transaction(tmp_path, _create_account(client, headers_a))
    headers_b, _ = _register(client, "bruno@example.com")
    category_id_b = _create_category(client, headers_b)

    response = client.patch(
        f"/api/v1/transactions/{transaction_id}",
        json={"category_id": category_id_b},
        headers=headers_a,
    )

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "CATEGORY_INVALID"
    transaction = client.get(f"/api/v1/transactions/{transaction_id}", headers=headers_a).json()
    assert (transaction["category"], transaction["categorization_source"]) == (
        None,
        "uncategorized",
    )


# --- inspector context -------------------------------------------------------------------------


def test_context_lists_earlier_operations_of_the_same_merchant(
    client: TestClient, tmp_path: Path
) -> None:
    headers, _ = _register(client)
    account_id = _create_account(client, headers)
    other_account_id = _create_account(client, headers, name="Livret A")
    for day in range(1, 8):
        _insert_transaction(
            tmp_path,
            account_id,
            booked_date=date(2026, 1, day),
            merchant="Cafe du Port",
            description_clean=f"CB CAFE DU PORT {day:02d}/01",
            amount_minor=-300 - day,
        )
    _insert_transaction(
        tmp_path,
        other_account_id,
        booked_date=date(2026, 1, 8),
        merchant="CAFE DU PORT",
        amount_minor=-450,
    )
    later = _insert_transaction(
        tmp_path, account_id, booked_date=date(2026, 3, 1), merchant="Cafe du Port"
    )
    _insert_transaction(tmp_path, account_id, booked_date=date(2026, 1, 9), merchant="Autre")
    selected = _insert_transaction(
        tmp_path, account_id, booked_date=date(2026, 1, 10), merchant="Cafe du Port"
    )

    body = client.get(f"/api/v1/transactions/{selected}/context", headers=headers).json()

    # The five latest before it, any account, merchant matched case-insensitively.
    rows = body["same_merchant"]
    assert [row["booked_date"] for row in rows] == [
        "2026-01-08",
        "2026-01-07",
        "2026-01-06",
        "2026-01-05",
        "2026-01-04",
    ]
    assert rows[0]["amount_minor"] == -450
    assert all(row["id"] not in {selected, later} for row in rows)


def test_context_matches_the_label_when_there_is_no_merchant(
    client: TestClient, tmp_path: Path
) -> None:
    headers, _ = _register(client)
    account_id = _create_account(client, headers)
    earlier = _insert_transaction(
        tmp_path, account_id, booked_date=date(2026, 1, 2), description_clean="PRLV SEPA XYZ"
    )
    _insert_transaction(
        tmp_path, account_id, booked_date=date(2026, 1, 3), description_clean="PRLV SEPA ABC"
    )
    selected = _insert_transaction(
        tmp_path, account_id, booked_date=date(2026, 1, 5), description_clean="PRLV SEPA XYZ"
    )

    body = client.get(f"/api/v1/transactions/{selected}/context", headers=headers).json()

    assert [row["id"] for row in body["same_merchant"]] == [earlier]


def _rule_payload(category_id: str, **overrides: object) -> dict[str, object]:
    return {
        "priority": 1,
        "match_field": "description_clean",
        "match_type": "contains",
        "pattern": "CARREFOUR",
        "category_id": category_id,
        "enabled": True,
        **overrides,
    }


def test_context_names_the_import_file_and_the_rule_that_filed_the_row(
    client: TestClient, tmp_path: Path
) -> None:
    headers, _ = _register(client)
    account_id = _create_account(client, headers)
    category_id = _create_category(client, headers)
    other_category_id = _create_category(client, headers, name="Loisirs")
    # Matches first by priority, but files another category: not the rule behind this row.
    client.post(
        "/api/v1/rules",
        json=_rule_payload(other_category_id, pattern="MARKET"),
        headers=headers,
    )
    rule = client.post(
        "/api/v1/rules", json=_rule_payload(category_id, priority=2), headers=headers
    ).json()
    by_rule = _insert_transaction(
        tmp_path,
        account_id,
        description_clean="PAIEMENT CARREFOUR MARKET",
        category_id=category_id,
        categorization_source="rule",
        needs_review=False,
    )
    by_hand = _insert_transaction(
        tmp_path,
        account_id,
        category_id=category_id,
        categorization_source="user",
        needs_review=False,
    )

    ruled = client.get(f"/api/v1/transactions/{by_rule}/context", headers=headers).json()
    hand = client.get(f"/api/v1/transactions/{by_hand}/context", headers=headers).json()

    assert ruled["rule"] == {
        "id": rule["id"],
        "match_field": "description_clean",
        "match_type": "contains",
        "pattern": "CARREFOUR",
    }
    assert ruled["import_file_name"] == "test.ofx"
    assert ruled["import_batch_id"] == _batch_id(tmp_path, by_rule)
    assert (hand["rule"], hand["series"]) == (None, None)


def test_a_recurring_charge_carries_its_series(client: TestClient, tmp_path: Path) -> None:
    user = register_user(client, "amelie@example.com")
    account_id = _create_account(client, user.headers)
    linked_id = _insert_transaction(tmp_path, account_id, description_clean="STREAMCO")
    unlinked_id = _insert_transaction(tmp_path, account_id, description_clean="BOULANGERIE")
    series_id = insert_series(
        tmp_path,
        user,
        account_id,
        label="STREAMCO",
        cadence="yearly",
        next_expected_date=date(2026, 11, 21),
    )
    link_occurrence(tmp_path, series_id, linked_id)

    items = client.get("/api/v1/transactions", headers=user.headers).json()["items"]
    detail = client.get(f"/api/v1/transactions/{linked_id}", headers=user.headers).json()
    context = client.get(f"/api/v1/transactions/{linked_id}/context", headers=user.headers).json()

    assert {item["id"]: item["recurring_series_id"] for item in items} == {
        linked_id: series_id,
        unlinked_id: None,
    }
    assert detail["recurring_series_id"] == series_id
    assert context["series"] == {
        "id": series_id,
        "cadence": "yearly",
        "next_expected_date": "2026-11-21",
    }
