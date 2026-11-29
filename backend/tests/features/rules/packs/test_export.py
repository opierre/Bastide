"""Tests for exporting a user's rules as a portable pack."""

from pathlib import Path

from fastapi.testclient import TestClient

from tests.factories import create_account, create_category, insert_transaction
from tests.features.rules.packs.helpers import (
    GROCERIES,
    SALARY,
    TRANSIT,
    category_id_for_key,
    entry,
    export_pack,
    import_pack,
    pack,
)
from tests.features.rules.test_rules import (
    _create_rule,
    _register,
)


def _categorized_labels(client: TestClient, headers: dict[str, str]) -> dict[str, str | None]:
    """Each transaction's label mapped to the i18n key it ended up categorized under."""
    items = client.get("/api/v1/transactions", headers=headers).json()["items"]
    return {
        item["description_clean"]: (item["category"]["name"] if item["category"] else None)
        for item in items
    }


# --- shape ---------------------------------------------------------------------------------


def test_export_emits_a_pack_in_rule_order(client: TestClient) -> None:
    headers, _ = _register(client)
    empty = export_pack(client, headers)
    assert (empty["pack"]["rules"], empty["omitted"]) == ([], [])
    import_pack(
        client,
        headers,
        pack=pack(entry("CARREFOUR", GROCERIES), entry("SNCF", TRANSIT)),
    )

    body = export_pack(client, headers)

    assert body["pack"]["format_version"] == 1
    assert body["pack"]["locale"] == "fr"
    assert body["omitted"] == []
    assert body["pack"]["rules"] == [
        {
            "field": "description_clean",
            "type": "contains",
            "pattern": "CARREFOUR",
            "category_key": GROCERIES,
            "enabled": True,
        },
        {
            "field": "description_clean",
            "type": "contains",
            "pattern": "SNCF",
            "category_key": TRANSIT,
            "enabled": True,
        },
    ]
    # No ids, no priorities, no owner; the name comes from the query or a default.
    assert "user_id" not in body["pack"]
    assert body["pack"]["name"] == "Bastide rules"
    assert export_pack(client, headers, name="Mes règles")["pack"]["name"] == "Mes règles"


# --- omissions -----------------------------------------------------------------------------


def test_regex_and_own_category_rules_are_omitted_so_the_pack_reimports(
    client: TestClient,
) -> None:
    headers, _ = _register(client)
    groceries = category_id_for_key(client, headers, GROCERIES)
    own_category = create_category(client, headers)
    _create_rule(client, headers, groceries, priority=1, pattern="CARREFOUR")
    regex = _create_rule(
        client, headers, groceries, priority=2, match_type="regex", pattern=r"SNCF \d+"
    )
    own = _create_rule(client, headers, own_category, priority=3, pattern="MON MAGASIN")

    exported = export_pack(client, headers)
    assert [rule["pattern"] for rule in exported["pack"]["rules"]] == ["CARREFOUR"]
    assert exported["omitted"] == [
        {"rule_id": regex["id"], "pattern": r"SNCF \d+", "reason": "regex"},
        {"rule_id": own["id"], "pattern": "MON MAGASIN", "reason": "user_category"},
    ]

    # What export emits never fails its own importer.
    headers_b, _ = _register(client, "bruno@example.com")
    status_code, body = import_pack(client, headers_b, pack=exported["pack"])

    assert status_code == 200
    assert body["created_count"] == 1
    assert body["unresolved"] == []


# --- enabled_only --------------------------------------------------------------------------


def test_enabled_only_excludes_disabled_rules(client: TestClient) -> None:
    headers, _ = _register(client)
    groceries = category_id_for_key(client, headers, GROCERIES)
    _create_rule(client, headers, groceries, priority=1, pattern="CARREFOUR")
    _create_rule(client, headers, groceries, priority=2, pattern="LIDL", enabled=False)

    everything = export_pack(client, headers)
    enabled = export_pack(client, headers, enabled_only=True)

    assert [rule["pattern"] for rule in everything["pack"]["rules"]] == ["CARREFOUR", "LIDL"]
    assert [rule["pattern"] for rule in enabled["pack"]["rules"]] == ["CARREFOUR"]
    assert [rule["enabled"] for rule in everything["pack"]["rules"]] == [True, False]


# --- round trip ----------------------------------------------------------------------------


def test_export_round_trips_to_the_same_categorization_on_a_second_user(
    client: TestClient, tmp_path: Path
) -> None:
    labels = ("PAIEMENT CARREFOUR MARKET", "SNCF CONNECT", "VIREMENT SALAIRE", "MYSTERE")

    headers_a, user_id_a = _register(client, "amelie@example.com")
    account_a = create_account(client, headers_a)
    for index, label in enumerate(labels):
        insert_transaction(
            tmp_path, account_a, description_clean=label, amount_minor=-100 * (index + 1)
        )
    import_pack(
        client,
        headers_a,
        pack=pack(
            entry("CARREFOUR", GROCERIES),
            entry("SNCF", TRANSIT),
            entry("VIREMENT SALAIRE", SALARY),
        ),
        apply_now=True,
    )

    exported = export_pack(client, headers_a)

    headers_b, user_id_b = _register(client, "bruno@example.com")
    account_b = create_account(client, headers_b)
    for index, label in enumerate(labels):
        insert_transaction(
            tmp_path, account_b, description_clean=label, amount_minor=-100 * (index + 1)
        )
    import_pack(client, headers_b, pack=exported["pack"], apply_now=True)

    assert _categorized_labels(client, headers_b) == _categorized_labels(client, headers_a)
    assert _categorized_labels(client, headers_b)["MYSTERE"] is None


# --- scoping -------------------------------------------------------------------------------


def test_export_never_leaks_another_users_rules(client: TestClient) -> None:
    headers_a, _ = _register(client, "amelie@example.com")
    import_pack(client, headers_a, pack=pack(entry("CARREFOUR", GROCERIES)))
    headers_b, _ = _register(client, "bruno@example.com")
    import_pack(client, headers_b, pack=pack(entry("SNCF", TRANSIT)))

    body_b = export_pack(client, headers_b)

    assert [rule["pattern"] for rule in body_b["pack"]["rules"]] == ["SNCF"]
    assert body_b["omitted"] == []
