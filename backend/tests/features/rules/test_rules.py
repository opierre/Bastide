"""Categorization rules: CRUD, apply, the rows each rule classed, and the preview."""

from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.features.imports.models import ImportBatch
from app.features.transactions.models import Transaction
from tests.api import register_user
from tests.db import open_session

FIXTURES = Path(__file__).resolve().parent.parent.parent / "fixtures" / "imports"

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

RULE_PAYLOAD = {
    "priority": 1,
    "match_field": "description_clean",
    "match_type": "contains",
    "pattern": "CARREFOUR",
    "enabled": True,
}


def _register(client: TestClient, email: str = "amelie@example.com") -> tuple[dict[str, str], str]:
    user = register_user(client, email)
    return user.headers, user.user_id


def _create_account(client: TestClient, headers: dict[str, str]) -> str:
    response = client.post("/api/v1/accounts", json=ACCOUNT_PAYLOAD, headers=headers)
    return response.json()["id"]


def _create_category(client: TestClient, headers: dict[str, str]) -> str:
    response = client.post("/api/v1/categories", json=CATEGORY_PAYLOAD, headers=headers)
    return response.json()["id"]


def _create_rule(
    client: TestClient, headers: dict[str, str], category_id: str, **overrides: object
) -> dict:
    payload = {**RULE_PAYLOAD, "category_id": category_id, **overrides}
    response = client.post("/api/v1/rules", json=payload, headers=headers)
    return response.json()


def _insert_transaction(
    tmp_path: Path,
    user_id: str,
    account_id: str,
    description_clean: str,
    amount_minor: int = -1000,
    category_id: str | None = None,
    categorization_source: str = "uncategorized",
    needs_review: bool = True,
) -> str:
    """Insert a transaction straight into the client's SQLite file (no transactions API yet)."""
    session = open_session(tmp_path / "test.db")
    batch = ImportBatch(
        user_id=user_id,
        account_id=account_id,
        source_format="ofx",
        file_name="test.ofx",
        file_hash=f"hash-{description_clean}-{amount_minor}",
        period_start=date(2026, 1, 1),
        period_end=date(2026, 1, 1),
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
        booked_date=date(2026, 1, 15),
        amount_minor=amount_minor,
        currency="EUR",
        description_raw=description_clean,
        description_clean=description_clean,
        category_id=category_id,
        categorization_source=categorization_source,
        needs_review=needs_review,
        dedup_hash=f"dedup-{description_clean}-{amount_minor}",
    )
    session.add(transaction)
    session.commit()
    transaction_id = transaction.id
    session.close()
    return transaction_id


def _fetch_transaction(client: TestClient, headers: dict[str, str], transaction_id: str) -> dict:
    response = client.get(f"/api/v1/transactions/{transaction_id}", headers=headers)
    assert response.status_code == 200
    return response.json()


def _apply(client: TestClient, headers: dict[str, str], **body: object) -> int:
    response = client.post("/api/v1/rules/apply", json=body, headers=headers)
    assert response.status_code == 200
    return response.json()["recategorized_count"]


def _counts(client: TestClient, headers: dict[str, str]) -> dict[str, int]:
    response = client.get("/api/v1/rules/match-counts", headers=headers)
    assert response.status_code == 200
    return {entry["rule_id"]: entry["match_count"] for entry in response.json()}


def _preview(client: TestClient, headers: dict[str, str], **overrides: object):
    payload = {
        "match_field": "description_clean",
        "match_type": "contains",
        "pattern": "CARREFOUR",
        **overrides,
    }
    return client.post("/api/v1/rules/preview", json=payload, headers=headers)


# --- CRUD --------------------------------------------------------------------------------


def test_a_user_creates_lists_edits_and_deletes_rules(client: TestClient) -> None:
    headers, _ = _register(client)
    category_id = _create_category(client, headers)

    rule = _create_rule(client, headers, category_id, priority=2)
    assert {k: rule[k] for k in RULE_PAYLOAD} == {**RULE_PAYLOAD, "priority": 2}
    assert rule["category_id"] == category_id
    system = next(
        c for c in client.get("/api/v1/categories", headers=headers).json() if c["is_system"]
    )
    first = _create_rule(client, headers, system["id"], priority=1, pattern="SNCF")
    assert [r["id"] for r in client.get("/api/v1/rules", headers=headers).json()] == [
        first["id"],
        rule["id"],
    ]

    patched = client.patch(
        f"/api/v1/rules/{rule['id']}", json={"priority": 5, "enabled": False}, headers=headers
    ).json()
    assert (patched["priority"], patched["enabled"], patched["pattern"]) == (5, False, "CARREFOUR")

    assert client.delete(f"/api/v1/rules/{rule['id']}", headers=headers).status_code == 204
    assert [r["id"] for r in client.get("/api/v1/rules", headers=headers).json()] == [first["id"]]


def test_another_users_rule_is_a_404(client: TestClient) -> None:
    headers_a, _ = _register(client, "amelie@example.com")
    rule = _create_rule(client, headers_a, _create_category(client, headers_a))
    headers_b, _ = _register(client, "bruno@example.com")

    for response in (
        client.patch(f"/api/v1/rules/{rule['id']}", json={"priority": 9}, headers=headers_b),
        client.delete(f"/api/v1/rules/{rule['id']}", headers=headers_b),
    ):
        assert response.status_code == 404
        assert response.json()["error"]["code"] == "RULE_NOT_FOUND"


def test_a_rule_with_a_bad_regex_or_a_foreign_category_is_refused(client: TestClient) -> None:
    headers_a, _ = _register(client, "amelie@example.com")
    category_id = _create_category(client, headers_a)
    rule = _create_rule(client, headers_a, category_id, pattern="CARREFOUR(")
    headers_b, _ = _register(client, "bruno@example.com")
    foreign_id = _create_category(client, headers_b)
    url = f"/api/v1/rules/{rule['id']}"

    for response, code in [
        (
            client.post(
                "/api/v1/rules",
                json={
                    **RULE_PAYLOAD,
                    "category_id": category_id,
                    "match_type": "regex",
                    "pattern": "CARREFOUR(",
                },
                headers=headers_a,
            ),
            "RULE_PATTERN_INVALID",
        ),
        # Checked against the resulting rule: switching to regex makes the stored pattern bad.
        (
            client.patch(url, json={"match_type": "regex"}, headers=headers_a),
            "RULE_PATTERN_INVALID",
        ),
        (
            client.post(
                "/api/v1/rules", json={**RULE_PAYLOAD, "category_id": foreign_id}, headers=headers_a
            ),
            "CATEGORY_INVALID",
        ),
        (
            client.patch(url, json={"category_id": foreign_id}, headers=headers_a),
            "CATEGORY_INVALID",
        ),
        (
            _preview(client, headers_a, match_type="regex", pattern="CARREFOUR("),
            "RULE_PATTERN_INVALID",
        ),
    ]:
        assert response.status_code == 422
        assert response.json()["error"]["code"] == code

    assert client.get("/api/v1/rules", headers=headers_a).json() == [rule]


# --- apply ---------------------------------------------------------------------------------


def test_apply_files_the_matching_rows_first_match_wins(client: TestClient, tmp_path: Path) -> None:
    headers, user_id = _register(client)
    account_id = _create_account(client, headers)
    groceries = _create_category(client, headers)
    other = client.post(
        "/api/v1/categories",
        json={"name": "Marchés", "kind": "expense", "icon": "store", "color": "cat2"},
        headers=headers,
    ).json()["id"]
    broad = _create_rule(client, headers, groceries, priority=2, pattern="CB")
    narrow = _create_rule(client, headers, other, priority=3, pattern="CARREFOUR")
    disabled = _create_rule(client, headers, other, priority=1, pattern="CITY", enabled=False)
    city = _insert_transaction(tmp_path, user_id, account_id, "CB CARREFOUR CITY")
    market = _insert_transaction(tmp_path, user_id, account_id, "CARREFOUR MARKET", -2500)
    cafe = _insert_transaction(tmp_path, user_id, account_id, "CAFE DU PORT", -350)
    picked = _insert_transaction(
        tmp_path,
        user_id,
        account_id,
        "CB BOULANGERIE",
        -450,
        category_id=other,
        categorization_source="user",
        needs_review=False,
    )

    assert _apply(client, headers) == 2

    filed = _fetch_transaction(client, headers, city)
    assert filed["category"]["id"] == groceries
    assert (filed["categorization_source"], filed["needs_review"]) == ("rule", False)
    assert _fetch_transaction(client, headers, market)["category"]["id"] == other
    untouched = _fetch_transaction(client, headers, cafe)
    assert (untouched["category"], untouched["categorization_source"]) == (None, "uncategorized")
    assert untouched["needs_review"] is True
    hand = _fetch_transaction(client, headers, picked)
    assert (hand["category"]["id"], hand["categorization_source"]) == (other, "user")
    # Hand-picked rows count for no rule.
    assert _counts(client, headers) == {broad["id"]: 1, narrow["id"]: 1, disabled["id"]: 0}


def test_apply_keeps_to_the_given_account_and_the_users_own_rows(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_a = _create_account(client, headers)
    account_b = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, "name": "Livret A"}, headers=headers
    ).json()["id"]
    _create_rule(client, headers, _create_category(client, headers))
    _insert_transaction(tmp_path, user_id, account_a, "PAIEMENT CARREFOUR MARKET")
    _insert_transaction(tmp_path, user_id, account_b, "PAIEMENT CARREFOUR MARKET", -2000)
    other_headers, other_id = _register(client, "bruno@example.com")
    _insert_transaction(
        tmp_path, other_id, _create_account(client, other_headers), "CARREFOUR", -3000
    )

    assert _apply(client, headers, account_id=account_a) == 1
    assert _apply(client, headers) == 1
    assert _apply(client, other_headers) == 0
    assert _counts(client, other_headers) == {}


# --- match counts --------------------------------------------------------------------------


def test_a_rule_keeps_its_rows_until_another_rule_or_the_user_takes_them(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_id = _create_account(client, headers)
    category_id = _create_category(client, headers)
    broad = _create_rule(client, headers, category_id, priority=2, pattern="CARREFOUR")
    city = _insert_transaction(tmp_path, user_id, account_id, "CB CARREFOUR CITY")
    market = _insert_transaction(tmp_path, user_id, account_id, "CARREFOUR MARKET", -2500)
    _apply(client, headers)

    # Disabled, the rule still holds the rows it classed.
    client.patch(f"/api/v1/rules/{broad['id']}", json={"enabled": False}, headers=headers)
    assert _counts(client, headers) == {broad["id"]: 2}
    client.patch(f"/api/v1/rules/{broad['id']}", json={"enabled": True}, headers=headers)

    # A narrower rule filing the same category takes the row over without changing it.
    narrow = _create_rule(client, headers, category_id, priority=1, pattern="CARREFOUR CITY")
    assert _apply(client, headers) == 0
    assert _counts(client, headers) == {broad["id"]: 1, narrow["id"]: 1}

    # A hand correction takes the row off its rule.
    other = client.post(
        "/api/v1/categories",
        json={"name": "Marchés", "kind": "expense", "icon": "store", "color": "cat2"},
        headers=headers,
    ).json()["id"]
    client.patch(f"/api/v1/transactions/{city}", json={"category_id": other}, headers=headers)
    assert _counts(client, headers) == {broad["id"]: 1, narrow["id"]: 0}

    # Deleting a rule keeps the category it filed.
    assert client.delete(f"/api/v1/rules/{broad['id']}", headers=headers).status_code == 204
    assert _fetch_transaction(client, headers, market)["category"]["id"] == category_id


def test_an_import_records_the_rule_that_classed_each_new_row(client: TestClient) -> None:
    headers, _ = _register(client)
    account_id = _create_account(client, headers)
    rule = _create_rule(client, headers, _create_category(client, headers), pattern="SUPERMARCHE")

    response = client.post(
        "/api/v1/imports",
        headers=headers,
        data={"account_id": account_id},
        files={"file": ("sample.ofx", (FIXTURES / "sample_sgml.ofx").read_bytes(), "text/plain")},
    )

    assert response.status_code == 201, response.json()
    assert _counts(client, headers) == {rule["id"]: 1}


# --- preview -------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("rows", "rule", "expected"),
    [
        (
            [("PAIEMENT CARREFOUR MARKET", -1000), ("CB CARREFOUR CITY", -2500), ("SNCF", -4500)],
            {},
            2,
        ),
        ([("CARREFOUR", -1000), ("CARREFOUR MARKET", -2500)], {"match_type": "equals"}, 1),
        (
            [("CB CARREFOUR 4979", -1000), ("CB CARREFOUR CITY", -2500), ("SNCF 4979", -4500)],
            {"match_type": "regex", "pattern": r"CARREFOUR \d{4}"},
            1,
        ),
        (
            [("SALAIRE", 285_000), ("PRIME", 120_000), ("CAFE", -350)],
            {"match_field": "amount", "match_type": "range", "pattern": "100000:"},
            2,
        ),
        (
            [("SALAIRE", 285_000), ("PRIME", 120_000), ("CAFE", -350)],
            {"match_field": "amount", "match_type": "range", "pattern": ":0"},
            1,
        ),
    ],
)
def test_the_preview_counts_what_the_rule_would_file(
    client: TestClient, tmp_path: Path, rows: list[tuple[str, int]], rule: dict, expected: int
) -> None:
    headers, user_id = _register(client)
    account_id = _create_account(client, headers)
    for description, amount in rows:
        _insert_transaction(tmp_path, user_id, account_id, description, amount)

    preview = _preview(client, headers, **rule)

    assert preview.status_code == 200
    assert preview.json()["match_count"] == expected
    # The preview saved nothing.
    assert client.get("/api/v1/rules", headers=headers).json() == []
    # And applying the same rule for real changes as many rows.
    _create_rule(client, headers, _create_category(client, headers), **rule)
    assert _apply(client, headers) == expected


def test_the_preview_shows_three_samples_of_the_users_rows(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_a = _create_account(client, headers)
    account_b = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, "name": "Livret A"}, headers=headers
    ).json()["id"]
    for index in range(4):
        _insert_transaction(tmp_path, user_id, account_a, "CB CARREFOUR CITY", -100 * (index + 1))
    _insert_transaction(tmp_path, user_id, account_b, "CB CARREFOUR CITY", -2500)
    other_headers, other_id = _register(client, "bruno@example.com")
    _insert_transaction(
        tmp_path, other_id, _create_account(client, other_headers), "CARREFOUR", -10
    )

    every = _preview(client, headers).json()
    one_account = _preview(client, headers, account_id=account_b).json()

    assert every["match_count"] == 5
    assert len(every["samples"]) == 3
    assert all("CARREFOUR" in s["description_clean"] for s in every["samples"])
    sample = one_account["samples"][0]
    assert (one_account["match_count"], sample["amount_minor"]) == (1, -2500)
    assert (sample["booked_date"], sample["category"]) == ("2026-01-15", None)
    assert _preview(client, headers, pattern="SNCF").json() == {"match_count": 0, "samples": []}
