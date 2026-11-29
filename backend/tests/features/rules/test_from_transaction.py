"""Learning a rule from a transaction: the suggested pattern, then correction → rule."""

from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from tests.factories import create_account, create_category, insert_transaction
from tests.features.rules.test_rules import (
    _create_rule,
    _fetch_transaction,
    _register,
)


def _from_transaction(
    client: TestClient,
    headers: dict[str, str],
    transaction_id: str,
    category_id: str,
    **overrides: object,
):
    payload = {
        "transaction_id": transaction_id,
        "match_field": "description_clean",
        "match_type": "contains",
        "pattern": "CARREFOUR",
        "category_id": category_id,
        "apply_now": True,
        **overrides,
    }
    return client.post("/api/v1/rules/from-transaction", json=payload, headers=headers)


def _suggestion(client: TestClient, headers: dict[str, str], transaction_id: str):
    return client.get(
        "/api/v1/rules/suggestion", params={"transaction_id": transaction_id}, headers=headers
    )


# --- the suggested pattern ------------------------------------------------------------------


@pytest.mark.parametrize(
    ("label", "pattern"),
    [
        ("PRLV SEPA CAISSE LOC EPARGNE", "CAISSE LOC EPARGNE"),
        # Dates, card digits and references are noise; the longest run left wins.
        ("PAIEMENT PAR CARTE 12/05 ELECTRICITE VERTE 14/05/2026", "ELECTRICITE VERTE"),
        ("CB 4979 SNCF CONNECT", "SNCF CONNECT"),
        ("VIR SEPA RECU NOVATECH SARL REF:20260514001", "RECU NOVATECH SARL"),
        ("PRLV EDF 12/05 ELECTRICITE VERTE ABONNEMENT", "ELECTRICITE VERTE ABONNEMENT"),
        ("PRLV AXA 4979 MMA", "AXA"),
        # Nothing but noise: the whole label.
        ("PRLV SEPA 14/05/2026 4979", "PRLV SEPA 14/05/2026 4979"),
    ],
)
def test_the_suggestion_keeps_the_label_words_that_name_the_payee(
    client: TestClient, tmp_path: Path, label: str, pattern: str
) -> None:
    headers, user_id = _register(client)
    transaction_id = insert_transaction(
        tmp_path, create_account(client, headers), description_clean=label
    )

    response = _suggestion(client, headers, transaction_id)

    assert response.status_code == 200
    assert response.json() == {
        "match_field": "description_clean",
        "match_type": "contains",
        "pattern": pattern,
    }


def test_the_suggestion_prefers_the_merchant_and_matches_its_own_row(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    with_merchant = insert_transaction(tmp_path, account_id, description_clean="CB CARREFOUR CITY")
    client.patch(
        f"/api/v1/transactions/{with_merchant}",
        json={"merchant": "CARREFOUR CITY"},
        headers=headers,
    )
    noisy = insert_transaction(
        tmp_path,
        account_id,
        description_clean="PAIEMENT CB 12/05 MONOPRIX PARIS 11 REF 998877",
        amount_minor=-2000,
    )

    assert _suggestion(client, headers, with_merchant).json() == {
        "match_field": "merchant",
        "match_type": "equals",
        "pattern": "CARREFOUR CITY",
    }
    # Posting a suggestion back catches the row it came from.
    suggestion = _suggestion(client, headers, noisy).json()
    preview = client.post("/api/v1/rules/preview", json=suggestion, headers=headers).json()
    assert [sample["id"] for sample in preview["samples"]] == [noisy]


# --- correction → rule ----------------------------------------------------------------------


def test_a_correction_becomes_the_last_rule_and_files_the_source_row(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    category_id = create_category(client, headers)
    first_id = insert_transaction(tmp_path, account_id, description_clean="PRLV CARREFOUR BANQUE")
    other_id = insert_transaction(
        tmp_path, account_id, description_clean="CB CARREFOUR CITY", amount_minor=-2500
    )

    first = _from_transaction(client, headers, first_id, category_id, apply_now=False)

    assert first.status_code == 201
    rule = first.json()["rule"]
    assert (rule["pattern"], rule["category_id"], rule["enabled"]) == (
        "CARREFOUR",
        category_id,
        True,
    )
    assert (rule["priority"], first.json()["recategorized_count"]) == (1, 0)
    source = _fetch_transaction(client, headers, first_id)
    assert source["category"]["id"] == category_id
    assert (source["categorization_source"], source["needs_review"]) == ("user", False)
    # Without apply_now, nothing else moves.
    assert _fetch_transaction(client, headers, other_id)["category"] is None

    # A learned rule goes after every other; a system category is a valid target.
    _create_rule(client, headers, category_id, priority=7, pattern="EDF")
    system = next(
        c for c in client.get("/api/v1/categories", headers=headers).json() if c["is_system"]
    )
    edf_id = insert_transaction(
        tmp_path, account_id, description_clean="PRLV EDF", amount_minor=-6000
    )
    learned = _from_transaction(
        client, headers, edf_id, system["id"], pattern="PRLV", apply_now=False
    )
    assert learned.json()["rule"]["priority"] == 8
    patterns = [r["pattern"] for r in client.get("/api/v1/rules", headers=headers).json()]
    assert patterns == ["CARREFOUR", "EDF", "PRLV"]


def test_apply_now_files_the_other_matches_but_never_a_hand_picked_row(
    client: TestClient, tmp_path: Path
) -> None:
    headers, user_id = _register(client)
    account_id = create_account(client, headers)
    category_id = create_category(client, headers)
    kept_category_id = create_category(client, headers)
    source_id = insert_transaction(tmp_path, account_id, description_clean="PRLV CARREFOUR BANQUE")
    other_id = insert_transaction(
        tmp_path, account_id, description_clean="CB CARREFOUR CITY", amount_minor=-2500
    )
    untouched_id = insert_transaction(
        tmp_path, account_id, description_clean="SNCF CONNECT", amount_minor=-4500
    )
    protected_id = insert_transaction(
        tmp_path,
        account_id,
        description_clean="CARREFOUR DRIVE",
        amount_minor=-3500,
        category_id=kept_category_id,
        categorization_source="user",
        needs_review=False,
    )

    response = _from_transaction(client, headers, source_id, category_id, apply_now=True)

    # The source row is the user's already: only the other match counts.
    assert response.json()["recategorized_count"] == 1
    other = _fetch_transaction(client, headers, other_id)
    assert (other["category"]["id"], other["categorization_source"]) == (category_id, "rule")
    assert _fetch_transaction(client, headers, untouched_id)["category"] is None
    assert _fetch_transaction(client, headers, protected_id)["category"]["id"] == kept_category_id


def test_a_refused_correction_creates_nothing_and_files_nothing(
    client: TestClient, tmp_path: Path
) -> None:
    headers_a, user_id_a = _register(client, "amelie@example.com")
    category_id = create_category(client, headers_a)
    transaction_id = insert_transaction(
        tmp_path, create_account(client, headers_a), description_clean="PRLV CARREFOUR BANQUE"
    )
    headers_b, user_id_b = _register(client, "bruno@example.com")
    foreign_category = create_category(client, headers_b)
    foreign_transaction = insert_transaction(
        tmp_path,
        create_account(client, headers_b),
        description_clean="CARREFOUR",
        amount_minor=-100,
    )

    for response, status, code in [
        (
            _from_transaction(
                client,
                headers_a,
                transaction_id,
                category_id,
                match_type="regex",
                pattern="CARREFOUR(",
            ),
            422,
            "RULE_PATTERN_INVALID",
        ),
        (
            _from_transaction(client, headers_a, transaction_id, foreign_category),
            422,
            "CATEGORY_INVALID",
        ),
        (
            _from_transaction(client, headers_a, foreign_transaction, category_id),
            404,
            "TRANSACTION_NOT_FOUND",
        ),
        (_suggestion(client, headers_a, foreign_transaction), 404, "TRANSACTION_NOT_FOUND"),
    ]:
        assert (response.status_code, response.json()["error"]["code"]) == (status, code)

    assert client.get("/api/v1/rules", headers=headers_a).json() == []
    assert _fetch_transaction(client, headers_a, transaction_id)["category"] is None
