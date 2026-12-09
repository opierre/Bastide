"""Categorization rules: CRUD, apply, the rows each rule classed, and the preview."""

from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from tests.api import register_user
from tests.factories import create_account, create_category, insert_transaction
from tests.features.recurring.factories import insert_series, link_occurrence

FIXTURES = Path(__file__).resolve().parent.parent.parent / "fixtures" / "imports"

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


def _create_rule(
    client: TestClient, headers: dict[str, str], category_id: str, **overrides: object
) -> dict:
    payload = {**RULE_PAYLOAD, "category_id": category_id, **overrides}
    response = client.post("/api/v1/rules", json=payload, headers=headers)
    return response.json()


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
    category_id = create_category(client, headers)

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
    rule = _create_rule(client, headers_a, create_category(client, headers_a))
    headers_b, _ = _register(client, "bruno@example.com")

    for response in (
        client.patch(f"/api/v1/rules/{rule['id']}", json={"priority": 9}, headers=headers_b),
        client.delete(f"/api/v1/rules/{rule['id']}", headers=headers_b),
    ):
        assert response.status_code == 404
        assert response.json()["error"]["code"] == "RULE_NOT_FOUND"


def test_a_rule_with_a_bad_regex_or_a_foreign_category_is_refused(client: TestClient) -> None:
    headers_a, _ = _register(client, "amelie@example.com")
    category_id = create_category(client, headers_a)
    rule = _create_rule(client, headers_a, category_id, pattern="CARREFOUR(")
    headers_b, _ = _register(client, "bruno@example.com")
    foreign_id = create_category(client, headers_b)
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
    account_id = create_account(client, headers)
    groceries = create_category(client, headers)
    other = client.post(
        "/api/v1/categories",
        json={"name": "Marchés", "kind": "expense", "icon": "store", "color": "cat2"},
        headers=headers,
    ).json()["id"]
    broad = _create_rule(client, headers, groceries, priority=2, pattern="CB")
    narrow = _create_rule(client, headers, other, priority=3, pattern="CARREFOUR")
    disabled = _create_rule(client, headers, other, priority=1, pattern="CITY", enabled=False)
    city = insert_transaction(tmp_path, account_id, description_clean="CB CARREFOUR CITY")
    market = insert_transaction(
        tmp_path, account_id, description_clean="CARREFOUR MARKET", amount_minor=-2500
    )
    cafe = insert_transaction(
        tmp_path, account_id, description_clean="CAFE DU PORT", amount_minor=-350
    )
    picked = insert_transaction(
        tmp_path,
        account_id,
        description_clean="CB BOULANGERIE",
        amount_minor=-450,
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


def test_rules_sharing_a_priority_evaluate_oldest_first(client: TestClient, tmp_path: Path) -> None:
    headers, _ = _register(client)
    account_id = create_account(client, headers)
    groceries = create_category(client, headers)
    other = client.post(
        "/api/v1/categories",
        json={"name": "Marchés", "kind": "expense", "icon": "store", "color": "cat2"},
        headers=headers,
    ).json()["id"]
    older = _create_rule(client, headers, groceries, priority=3, pattern="CB")
    newer = _create_rule(client, headers, other, priority=3, pattern="MARKET")
    row = insert_transaction(tmp_path, account_id, description_clean="CB EXEMPLE MARKET")

    listed = client.get("/api/v1/rules", headers=headers).json()
    assert [r["id"] for r in listed] == [older["id"], newer["id"]]
    assert _apply(client, headers) == 1
    assert _fetch_transaction(client, headers, row)["category"]["id"] == groceries


def test_apply_keeps_to_the_given_account_and_the_users_own_rows(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_a = create_account(client, headers)
    account_b = create_account(client, headers, name="Livret A")
    _create_rule(client, headers, create_category(client, headers))
    insert_transaction(tmp_path, account_a, description_clean="PAIEMENT CARREFOUR MARKET")
    insert_transaction(
        tmp_path, account_b, description_clean="PAIEMENT CARREFOUR MARKET", amount_minor=-2000
    )
    other_headers, other_id = _register(client, "bruno@example.com")
    insert_transaction(
        tmp_path,
        create_account(client, other_headers),
        description_clean="CARREFOUR",
        amount_minor=-3000,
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
    account_id = create_account(client, headers)
    category_id = create_category(client, headers)
    broad = _create_rule(client, headers, category_id, priority=2, pattern="CARREFOUR")
    city = insert_transaction(tmp_path, account_id, description_clean="CB CARREFOUR CITY")
    market = insert_transaction(
        tmp_path, account_id, description_clean="CARREFOUR MARKET", amount_minor=-2500
    )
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
    account_id = create_account(client, headers)
    rule = _create_rule(client, headers, create_category(client, headers), pattern="SUPERMARCHE")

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
        # Text the engine folds beyond SQL's ASCII-only lower().
        (
            [("Café du Port", -350), ("CAFÉ DU PORT", -400), ("CAFE DU PORT", -500)],
            {"pattern": "café"},
            2,
        ),
        # U+212A KELVIN SIGN, which str.lower() turns into "k".
        ([("CB \u212aIOSQUE GARE", -200), ("CB LIBRAIRIE", -300)], {"pattern": "kiosque"}, 1),
    ],
)
def test_the_preview_counts_what_the_rule_would_file(
    client: TestClient, tmp_path: Path, rows: list[tuple[str, int]], rule: dict, expected: int
) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    for description, amount in rows:
        insert_transaction(tmp_path, account_id, description_clean=description, amount_minor=amount)

    preview = _preview(client, headers, **rule)

    assert preview.status_code == 200
    assert preview.json()["match_count"] == expected
    # The preview saved nothing.
    assert client.get("/api/v1/rules", headers=headers).json() == []
    # And applying the same rule for real changes as many rows.
    _create_rule(client, headers, create_category(client, headers), **rule)
    assert _apply(client, headers) == expected


def test_the_preview_counts_only_rows_booked_from_its_start_date(
    client: TestClient, tmp_path: Path
) -> None:
    headers, _ = _register(client)
    account_id = create_account(client, headers)
    for day in (date(2026, 1, 31), date(2026, 2, 1), date(2026, 3, 9)):
        insert_transaction(tmp_path, account_id, booked_date=day)

    preview = _preview(client, headers, applies_from="2026-02-01").json()

    assert preview["match_count"] == 2


def test_the_preview_shows_three_samples_of_the_users_rows(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_a = create_account(client, headers)
    account_b = create_account(client, headers, name="Livret A")
    for index in range(4):
        insert_transaction(
            tmp_path,
            account_a,
            description_clean="CB CARREFOUR CITY",
            amount_minor=-100 * (index + 1),
        )
    insert_transaction(
        tmp_path, account_b, description_clean="CB CARREFOUR CITY", amount_minor=-2500
    )
    other_headers, other_id = _register(client, "bruno@example.com")
    insert_transaction(
        tmp_path,
        create_account(client, other_headers),
        description_clean="CARREFOUR",
        amount_minor=-10,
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


def test_a_preview_sample_shows_the_category_the_row_already_carries(
    client: TestClient, tmp_path: Path
) -> None:
    headers, _ = _register(client)
    account_id = create_account(client, headers)
    groceries = create_category(client, headers)
    insert_transaction(tmp_path, account_id, category_id=groceries)

    [sample] = _preview(client, headers).json()["samples"]

    assert sample["category"]["id"] == groceries


def test_a_preview_sample_carries_the_series_its_row_belongs_to(
    client: TestClient, tmp_path: Path
) -> None:
    user = register_user(client, "amelie@example.com")
    account_id = create_account(client, user.headers)
    linked_id = insert_transaction(tmp_path, account_id, description_clean="CARREFOUR DRIVE")
    other_id = insert_transaction(tmp_path, account_id, description_clean="CARREFOUR MARKET")
    series_id = insert_series(
        tmp_path, user, account_id, label="CARREFOUR DRIVE", next_expected_date=date(2026, 2, 15)
    )
    link_occurrence(tmp_path, series_id, linked_id)

    samples = _preview(client, user.headers).json()["samples"]

    assert {sample["id"]: sample["recurring_series_id"] for sample in samples} == {
        linked_id: series_id,
        other_id: None,
    }
