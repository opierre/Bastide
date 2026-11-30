"""Tests for previewing and importing a rule pack."""

from pathlib import Path

from fastapi.testclient import TestClient

from app.features.rules.packs.schema import LinkedLogo, is_allowed_logo_url
from app.features.rules.packs.service import _load_builtin_packs
from tests.factories import create_account, create_category, insert_transaction
from tests.features.rules.packs.helpers import (
    GROCERIES,
    SALARY,
    TRANSIT,
    category_id_for_key,
    entry,
    import_pack,
    pack,
    preview,
)
from tests.features.rules.test_rules import (
    _create_rule,
    _register,
)

BUILTIN_ID = "fr-common.v1"


def _rules(client: TestClient, headers: dict[str, str]) -> list[dict]:
    return client.get("/api/v1/rules", headers=headers).json()


# --- ordering ------------------------------------------------------------------------------


def test_a_pack_imports_in_order_after_the_users_existing_rules(client: TestClient) -> None:
    headers, _ = _register(client)
    own_category = create_category(client, headers)
    _create_rule(client, headers, own_category, priority=1, pattern="MON MAGASIN")
    _create_rule(client, headers, own_category, priority=2, pattern="MON AUTRE")

    _, body = import_pack(
        client,
        headers,
        pack=pack(
            entry("CARREFOUR", GROCERIES),
            entry("SNCF", TRANSIT),
            entry("VIREMENT SALAIRE", SALARY, enabled=False),
        ),
    )

    assert body["created_count"] == 3
    rules = _rules(client, headers)
    assert [rule["pattern"] for rule in rules] == [
        "MON MAGASIN",
        "MON AUTRE",
        "CARREFOUR",
        "SNCF",
        "VIREMENT SALAIRE",
    ]
    assert [rule["priority"] for rule in rules] == [1, 2, 3, 4, 5]
    assert [rule["enabled"] for rule in rules] == [True, True, True, True, False]


# --- deduplication -------------------------------------------------------------------------


def test_an_entry_repeated_in_the_pack_or_held_already_is_skipped(client: TestClient) -> None:
    headers, _ = _register(client)
    transit = category_id_for_key(client, headers, TRANSIT)
    _create_rule(client, headers, transit, pattern="sncf")
    payload = pack(
        entry("CARREFOUR", GROCERIES),
        entry("carrefour", GROCERIES),
        entry("CARREFOUR", GROCERIES),
        # The same pattern on another category is another rule.
        entry("CARREFOUR", TRANSIT),
        entry("SNCF", TRANSIT),
    )

    _, body = import_pack(client, headers, pack=payload)

    assert (body["created_count"], body["skipped_count"]) == (2, 3)
    assert [rule["pattern"] for rule in _rules(client, headers)] == [
        "sncf",
        "CARREFOUR",
        "CARREFOUR",
    ]


def test_importing_the_same_pack_twice_creates_nothing_the_second_time(client: TestClient) -> None:
    headers, _ = _register(client)
    payload = pack(entry("CARREFOUR", GROCERIES), entry("SNCF", TRANSIT))

    _, first = import_pack(client, headers, pack=payload)
    _, second = import_pack(client, headers, pack=payload)

    assert first["created_count"] == 2
    assert second == {
        "created_count": 0,
        "skipped_count": 2,
        "unresolved": [],
        "recategorized_count": 0,
        "logo_count": 0,
        "logo_skipped_count": 0,
        "logo_failures": [],
    }
    assert len(_rules(client, headers)) == 2


# --- apply_now -----------------------------------------------------------------------------


def test_apply_now_never_overrides_a_user_categorized_row(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    own_category = create_category(client, headers)
    insert_transaction(
        tmp_path,
        account_id,
        description_clean="CB CARREFOUR CITY",
        category_id=own_category,
        categorization_source="user",
        needs_review=False,
    )
    insert_transaction(
        tmp_path, account_id, description_clean="PAIEMENT CARREFOUR", amount_minor=-2500
    )

    _, body = import_pack(client, headers, pack=pack(entry("CARREFOUR", GROCERIES)), apply_now=True)

    assert body["recategorized_count"] == 1
    items = client.get("/api/v1/transactions", headers=headers).json()["items"]
    corrected = [item for item in items if item["description_clean"] == "CB CARREFOUR CITY"][0]
    assert corrected["category"]["id"] == own_category
    assert corrected["categorization_source"] == "user"


# --- preview -------------------------------------------------------------------------------


def test_preview_counts_what_the_pack_would_categorize(client: TestClient, tmp_path: Path) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    insert_transaction(tmp_path, account_id, description_clean="PAIEMENT CARREFOUR MARKET")
    insert_transaction(
        tmp_path, account_id, description_clean="CB CARREFOUR CITY", amount_minor=-2500
    )
    insert_transaction(tmp_path, account_id, description_clean="SNCF CONNECT", amount_minor=-4500)
    insert_transaction(tmp_path, account_id, description_clean="MYSTERE", amount_minor=-100)
    for index in range(3):
        insert_transaction(
            tmp_path, account_id, description_clean="CB CARREFOUR", amount_minor=-100 * (index + 2)
        )
    insert_transaction(
        tmp_path,
        account_id,
        description_clean="CARREFOUR DRIVE",
        amount_minor=-900,
        category_id=create_category(client, headers),
        categorization_source="user",
        needs_review=False,
    )
    other_headers, other_id = _register(client, "bruno@example.com")
    insert_transaction(
        tmp_path, create_account(client, other_headers), description_clean="SNCF", amount_minor=-10
    )

    # « CB » and « CARREFOUR » both match a « CB CARREFOUR » row: it counts once. A row the
    # user filed by hand, or another user's, counts for nothing.
    _, body = preview(
        client,
        headers,
        pack=pack(entry("CARREFOUR", GROCERIES), entry("SNCF", TRANSIT), entry("CB", TRANSIT)),
    )

    assert body["would_match_count"] == 6
    assert (body["total"], body["new_count"]) == (3, 3)
    assert len(body["samples"]) == 3
    # The preview saved nothing.
    assert _rules(client, headers) == []


def test_preview_counts_agree_with_the_subsequent_import(client: TestClient) -> None:
    headers, _ = _register(client)
    groceries = category_id_for_key(client, headers, GROCERIES)
    _create_rule(client, headers, groceries, pattern="CARREFOUR")
    payload = pack(
        entry("CARREFOUR", GROCERIES),
        entry("SNCF", TRANSIT),
        entry("MYSTERE", "category.invented"),
    )

    _, previewed = preview(client, headers, pack=payload)
    _, imported = import_pack(client, headers, pack=payload)

    assert previewed["new_count"] == imported["created_count"] == 1
    assert previewed["duplicate_count"] == imported["skipped_count"] == 1
    assert previewed["unresolved"] == imported["unresolved"] == ["category.invented"]


# --- the bundled pack ----------------------------------------------------------------------


def test_the_bundled_pack_is_listed(client: TestClient) -> None:
    headers, _ = _register(client)

    body = client.get("/api/v1/rules/packs/builtin", headers=headers).json()

    assert [entry_["id"] for entry_ in body] == [BUILTIN_ID]
    assert body[0]["locale"] == "fr"
    assert body[0]["rule_count"] > 0
    assert body[0]["imported"] is False


def _builtin_imported(client: TestClient, headers: dict[str, str]) -> bool:
    body = client.get("/api/v1/rules/packs/builtin", headers=headers).json()
    return next(entry_ for entry_ in body if entry_["id"] == BUILTIN_ID)["imported"]


def test_the_bundled_pack_is_marked_imported_for_its_importer_only(client: TestClient) -> None:
    headers_a, _ = _register(client)
    headers_b, _ = _register(client, "bruno@example.com")

    # Neither a preview nor an uploaded pack marks the bundled one.
    preview(client, headers_a, builtin_id=BUILTIN_ID)
    import_pack(client, headers_a, pack=pack(entry("CARREFOUR")))
    assert _builtin_imported(client, headers_a) is False

    import_pack(client, headers_a, builtin_id=BUILTIN_ID)
    _, again = import_pack(client, headers_a, builtin_id=BUILTIN_ID)

    assert again["created_count"] == 0
    assert _builtin_imported(client, headers_a) is True
    assert _builtin_imported(client, headers_b) is False
    assert len(_rules(client, headers_b)) == 0


def test_every_bundled_pack_key_resolves_on_a_freshly_seeded_user(client: TestClient) -> None:
    headers, _ = _register(client)

    _, body = import_pack(client, headers, builtin_id=BUILTIN_ID)

    bundled = _load_builtin_packs()[BUILTIN_ID]
    assert body["unresolved"] == []
    assert body["created_count"] == len(bundled.rules)
    # Its linked logos are skipped unless the user asks to download them.
    linked = sum(rule.logo is not None for rule in bundled.rules)
    assert (body["logo_count"], body["logo_skipped_count"], body["logo_failures"]) == (
        0,
        linked,
        [],
    )


def test_every_bundled_pack_logo_is_a_licensed_wikimedia_link() -> None:
    """A repo guard: the bundled pack ships no picture, each logo is a licensed Commons link."""
    # Loading validates the pack through the same models as an uploaded one.
    rules = _load_builtin_packs()[BUILTIN_ID].rules
    logos = [rule.logo for rule in rules if rule.logo is not None]

    assert logos
    for logo in logos:
        assert isinstance(logo, LinkedLogo)
        assert is_allowed_logo_url(logo.url)
        # Commons only: `/wikipedia/en/` and the like hold non-free, fair-use uploads.
        assert logo.url.startswith("https://upload.wikimedia.org/wikipedia/commons/")
        assert logo.license.strip()
        assert logo.source.startswith("https://commons.wikimedia.org/wiki/File:")


def test_the_bundled_pack_imports_and_applies(client: TestClient, tmp_path: Path) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    insert_transaction(tmp_path, account_id, description_clean="RETRAIT DAB 12/01 PARIS")
    insert_transaction(
        tmp_path, account_id, description_clean="VIREMENT SALAIRE", amount_minor=285_000
    )
    insert_transaction(
        tmp_path, account_id, description_clean="VIR EMIS M DUPONT", amount_minor=-3000
    )

    _, body = import_pack(client, headers, builtin_id=BUILTIN_ID, apply_now=True)

    assert body["recategorized_count"] == 2
    items = client.get("/api/v1/transactions", headers=headers).json()["items"]
    by_label = {item["description_clean"]: item for item in items}
    assert by_label["RETRAIT DAB 12/01 PARIS"]["category"]["name"] == "category.other.cash"
    assert by_label["VIREMENT SALAIRE"]["category"]["name"] == "category.income.salary"
    # A `VIR EMIS` is as likely a friend's reimbursement as a move between the user's own
    # accounts, so the pack deliberately carries no rule for it: the row reaches the review queue.
    assert by_label["VIR EMIS M DUPONT"]["category"] is None
    assert by_label["VIR EMIS M DUPONT"]["needs_review"] is True
