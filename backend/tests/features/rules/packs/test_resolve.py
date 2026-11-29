"""A pack names categories by system i18n key; resolving a key never reaches a user's own."""

from fastapi.testclient import TestClient

from tests.features.rules.packs.helpers import (
    GROCERIES,
    SALARY,
    category_id_for_key,
    entry,
    import_pack,
    pack,
)
from tests.features.rules.test_rules import _register


def _own_category(client: TestClient, headers: dict[str, str], name: str) -> dict:
    return client.post(
        "/api/v1/categories",
        json={"name": name, "kind": "expense", "icon": "x", "color": "cat3"},
        headers=headers,
    ).json()


def test_a_key_resolves_to_the_system_category_only(client: TestClient) -> None:
    # A user category named like a key belongs to its owner: a pack never binds it.
    headers_b, _ = _register(client, "bruno@example.com")
    brunos = _own_category(client, headers_b, GROCERIES)
    headers, _ = _register(client, "amelie@example.com")
    _own_category(client, headers, "category.my.custom")

    status_code, body = import_pack(
        client,
        headers,
        pack=pack(entry("CARREFOUR", GROCERIES), entry("MON MAGASIN", "category.my.custom")),
    )

    assert status_code == 200
    assert (body["created_count"], body["unresolved"]) == (1, ["category.my.custom"])
    rule = client.get("/api/v1/rules", headers=headers).json()[0]
    assert rule["category_id"] == category_id_for_key(client, headers, GROCERIES)
    assert rule["category_id"] != brunos["id"]


def test_an_unknown_key_is_reported_once_and_its_rules_skipped(client: TestClient) -> None:
    headers, _ = _register(client)
    before = client.get("/api/v1/categories", headers=headers).json()

    _, body = import_pack(
        client,
        headers,
        pack=pack(
            entry("CARREFOUR", GROCERIES),
            entry("UN", "category.invented"),
            entry("DEUX", "category.invented"),
            entry("TROIS", "category.other_invention"),
            entry("VIREMENT SALAIRE", SALARY),
        ),
    )

    assert body["created_count"] == 2
    assert body["unresolved"] == ["category.invented", "category.other_invention"]
    # No category is invented for it.
    assert client.get("/api/v1/categories", headers=headers).json() == before
