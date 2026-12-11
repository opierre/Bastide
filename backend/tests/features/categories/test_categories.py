"""Categories: the seeded system catalog plus the user's own categories."""

from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from tests.api import register, register_user
from tests.factories import create_account, insert_transaction
from tests.features.recurring.factories import insert_series, read_series

VACANCES = {"name": "Vacances", "kind": "expense", "icon": "flight", "color": "cat3"}


def _system_category_id(client: TestClient, headers: dict[str, str]) -> str:
    categories = client.get("/api/v1/categories", headers=headers).json()
    return next(c["id"] for c in categories if c["name"] == "category.food")


def test_a_user_creates_renames_recolours_and_deletes_a_category(client: TestClient) -> None:
    headers = register(client)

    created = client.post("/api/v1/categories", json=VACANCES, headers=headers)
    assert created.status_code == 201
    category_id = created.json()["id"]
    assert created.json()["is_system"] is False

    updated = client.patch(
        f"/api/v1/categories/{category_id}",
        json={"name": "Voyages", "color": "cat5"},
        headers=headers,
    )
    assert updated.status_code == 200
    assert (updated.json()["name"], updated.json()["color"]) == ("Voyages", "cat5")

    listed = client.get("/api/v1/categories", headers=headers).json()
    assert "Voyages" in {c["name"] for c in listed}

    assert client.delete(f"/api/v1/categories/{category_id}", headers=headers).status_code == 204
    remaining = client.get("/api/v1/categories", headers=headers).json()
    assert [c for c in remaining if not c["is_system"]] == []


def test_deleting_a_category_in_use_takes_its_subcategories_and_rules_and_unfiles_its_rows(
    client: TestClient, tmp_path: Path
) -> None:
    headers = register(client)
    url = "/api/v1/categories"
    parent = client.post(url, json=VACANCES, headers=headers).json()["id"]
    child = client.post(
        url, json={**VACANCES, "name": "Hôtels", "parent_id": parent}, headers=headers
    )
    child_id = child.json()["id"]
    kept = client.post(url, json={**VACANCES, "name": "Sorties"}, headers=headers).json()["id"]
    rule = {"priority": 1, "match_field": "description_clean", "match_type": "contains"}
    for pattern, category_id in (("HOTEL DU LAC", child_id), ("CAFE DU PORT", kept)):
        created = client.post(
            "/api/v1/rules",
            json={**rule, "pattern": pattern, "category_id": category_id},
            headers=headers,
        )
        assert created.status_code == 201
    account_id = create_account(client, headers)
    by_rule = insert_transaction(tmp_path, account_id, description_clean="HOTEL DU LAC")
    by_user = insert_transaction(tmp_path, account_id, description_clean="TRAIN DE NUIT")
    untouched = insert_transaction(tmp_path, account_id, description_clean="CAFE DU PORT")
    client.post("/api/v1/rules/apply", json={}, headers=headers)
    client.patch(f"/api/v1/transactions/{by_user}", json={"category_id": parent}, headers=headers)
    filed = client.get(f"/api/v1/transactions/{by_rule}", headers=headers).json()
    assert filed["category"]["id"] == child_id

    assert client.delete(f"{url}/{parent}", headers=headers).status_code == 204

    own = [c["id"] for c in client.get(url, headers=headers).json() if not c["is_system"]]
    assert own == [kept]
    rules = client.get("/api/v1/rules", headers=headers).json()
    assert [r["category_id"] for r in rules] == [kept]
    for transaction_id in (by_rule, by_user):
        row = client.get(f"/api/v1/transactions/{transaction_id}", headers=headers).json()
        assert (row["category"], row["categorization_source"], row["needs_review"]) == (
            None,
            "uncategorized",
            True,
        )
    row = client.get(f"/api/v1/transactions/{untouched}", headers=headers).json()
    assert row["category"]["id"] == kept


def test_deleting_a_category_with_a_replacement_moves_its_rows_rules_and_series_to_it(
    client: TestClient, tmp_path: Path
) -> None:
    owner = register_user(client)
    headers = owner.headers
    url = "/api/v1/categories"
    parent = client.post(url, json=VACANCES, headers=headers).json()["id"]
    child_id = client.post(
        url, json={**VACANCES, "name": "Hôtels", "parent_id": parent}, headers=headers
    ).json()["id"]
    target = client.post(url, json={**VACANCES, "name": "Loisirs"}, headers=headers).json()["id"]
    rule = {"priority": 1, "match_field": "description_clean", "match_type": "contains"}
    client.post(
        "/api/v1/rules",
        json={**rule, "pattern": "HOTEL DU LAC", "category_id": child_id},
        headers=headers,
    )
    account_id = create_account(client, headers)
    by_rule = insert_transaction(tmp_path, account_id, description_clean="HOTEL DU LAC")
    by_user = insert_transaction(tmp_path, account_id, description_clean="TRAIN DE NUIT")
    client.post("/api/v1/rules/apply", json={}, headers=headers)
    client.patch(f"/api/v1/transactions/{by_user}", json={"category_id": parent}, headers=headers)
    series_id = insert_series(
        tmp_path, owner, account_id, label="Club de voile", next_expected_date=date(2026, 3, 1)
    )
    client.patch(f"/api/v1/recurring/{series_id}", json={"category_id": child_id}, headers=headers)

    response = client.delete(f"{url}/{parent}", params={"replacement_id": target}, headers=headers)

    assert response.status_code == 204
    own = [c["id"] for c in client.get(url, headers=headers).json() if not c["is_system"]]
    assert own == [target]
    rules = client.get("/api/v1/rules", headers=headers).json()
    assert [r["category_id"] for r in rules] == [target]
    for transaction_id, source in ((by_rule, "rule"), (by_user, "user")):
        row = client.get(f"/api/v1/transactions/{transaction_id}", headers=headers).json()
        assert (row["category"]["id"], row["categorization_source"], row["needs_review"]) == (
            target,
            source,
            False,
        )
    series = read_series(client, owner, series_id)
    assert series is not None
    assert series.category_id == target


@pytest.mark.parametrize("replacement", ["self", "child", "foreign"])
def test_a_replacement_being_deleted_or_not_assignable_is_refused(
    client: TestClient, replacement: str
) -> None:
    headers = register(client)
    url = "/api/v1/categories"
    parent = client.post(url, json=VACANCES, headers=headers).json()["id"]
    child_id = client.post(
        url, json={**VACANCES, "name": "Hôtels", "parent_id": parent}, headers=headers
    ).json()["id"]
    other = register(client, email="bruno@example.com")
    foreign = client.post(url, json=VACANCES, headers=other).json()["id"]
    replacement_id = {"self": parent, "child": child_id, "foreign": foreign}[replacement]

    response = client.delete(
        f"{url}/{parent}", params={"replacement_id": replacement_id}, headers=headers
    )

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "CATEGORY_REPLACEMENT_INVALID"
    own = {c["id"] for c in client.get(url, headers=headers).json() if not c["is_system"]}
    assert own == {parent, child_id}


def test_the_system_catalog_is_listed_as_i18n_keys_and_is_read_only(client: TestClient) -> None:
    headers = register(client)
    category_id = _system_category_id(client, headers)

    system = next(
        c
        for c in client.get("/api/v1/categories", headers=headers).json()
        if c["id"] == category_id
    )
    assert (system["is_system"], system["user_id"]) == (True, None)

    patched = client.patch(
        f"/api/v1/categories/{category_id}", json={"name": "Hacked"}, headers=headers
    )
    deleted = client.delete(f"/api/v1/categories/{category_id}", headers=headers)
    for response in (patched, deleted):
        assert response.status_code == 404
        assert response.json()["error"]["code"] == "CATEGORY_NOT_FOUND"


def test_another_users_category_is_a_404(client: TestClient) -> None:
    owner = register(client, "amelie@example.com")
    category_id = client.post("/api/v1/categories", json=VACANCES, headers=owner).json()["id"]
    stranger = register(client, "bruno@example.com")

    response = client.patch(
        f"/api/v1/categories/{category_id}", json={"name": "Hacked"}, headers=stranger
    )

    assert response.status_code == 404
    assert response.json()["error"]["code"] == "CATEGORY_NOT_FOUND"


def test_a_hex_colour_is_refused(client: TestClient) -> None:
    headers = register(client)

    response = client.post(
        "/api/v1/categories", json={**VACANCES, "color": "#8B5CF6"}, headers=headers
    )

    assert response.status_code == 422
