"""Categories: the seeded system catalog plus the user's own categories."""

from fastapi.testclient import TestClient

from tests.api import register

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
