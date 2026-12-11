"""Accounts: CRUD, archive-on-delete, deferred cards, the bank account id, list figures."""

from datetime import date

import pytest
from fastapi.testclient import TestClient

from tests.api import register

ACCOUNT_PAYLOAD = {
    "name": "Compte courant",
    "type": "checking",
    "institution": "BNP Paribas",
    "opening_balance_minor": 150_000,
}
ACCTID = "0001234567"


def _create(client: TestClient, headers: dict[str, str], **overrides: object) -> dict:
    response = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, **overrides}, headers=headers
    )
    assert response.status_code == 201, response.text
    return response.json()


def _card(**overrides: object) -> dict[str, object]:
    return {**ACCOUNT_PAYLOAD, "name": "Carte différée", "type": "deferred_card", **overrides}


def test_a_user_creates_edits_and_archives_an_account(client: TestClient) -> None:
    headers = register(client, currency="eur")

    created = _create(client, headers)
    assert created["currency"] == "EUR"
    assert created["balance_minor"] == 150_000
    assert created["archived"] is False
    account_id = created["id"]
    listed = client.get("/api/v1/accounts", headers=headers).json()
    assert [a["id"] for a in listed] == [account_id]

    patched = client.patch(
        f"/api/v1/accounts/{account_id}",
        json={"name": "Livret A", "type": "savings", "opening_balance_minor": 100_000},
        headers=headers,
    ).json()
    assert (patched["name"], patched["type"], patched["institution"]) == (
        "Livret A",
        "savings",
        "BNP Paribas",
    )
    # Correcting the opening balance moves the balance by the same delta.
    assert patched["balance_minor"] == 100_000

    assert client.delete(f"/api/v1/accounts/{account_id}", headers=headers).status_code == 204
    overview = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()
    archived = overview["account"]
    assert archived["archived"] is True
    assert client.get("/api/v1/accounts", headers=headers).json() == []


def test_a_declared_currency_wins_over_the_users(client: TestClient) -> None:
    # A statement's CURDEF describes the account; the profile is only the fallback.
    headers = register(client, currency="eur")

    assert _create(client, headers, currency="usd")["currency"] == "USD"


@pytest.mark.parametrize("overrides", [{"currency": "€"}, {"type": "crypto"}])
def test_a_malformed_account_is_refused(client: TestClient, overrides: dict) -> None:
    headers = register(client)

    response = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, **overrides}, headers=headers
    )

    assert response.status_code == 422


def test_another_users_account_is_a_404(client: TestClient) -> None:
    account_id = _create(client, register(client, "amelie@example.com"))["id"]
    stranger = register(client, "bruno@example.com")
    url = f"/api/v1/accounts/{account_id}"

    for response in (
        client.get(f"{url}/overview", headers=stranger),
        client.patch(url, json={"name": "Hacked"}, headers=stranger),
        client.delete(url, headers=stranger),
    ):
        assert response.status_code == 404
        assert response.json()["error"]["code"] == "ACCOUNT_NOT_FOUND"


def test_a_deferred_card_names_the_account_it_is_settled_from(client: TestClient) -> None:
    headers = register(client)
    checking_id = _create(client, headers)["id"]
    savings_id = _create(client, headers, type="savings")["id"]

    card = _create(client, headers, **_card(settlement_account_id=checking_id))
    assert card["settlement_account_id"] == checking_id

    url = f"/api/v1/accounts/{card['id']}"
    moved = client.patch(url, json={"settlement_account_id": savings_id}, headers=headers)
    renamed = client.patch(url, json={"name": "Visa"}, headers=headers)
    retyped = client.patch(url, json={"type": "credit"}, headers=headers)
    assert moved.json()["settlement_account_id"] == savings_id
    # A patch that doesn't mention it leaves it alone; one that ends the card clears it.
    assert renamed.json()["settlement_account_id"] == savings_id
    assert retyped.json()["settlement_account_id"] is None


def test_a_deferred_card_needs_a_valid_settlement_account(client: TestClient) -> None:
    headers = register(client)
    checking_id = _create(client, headers)["id"]
    card_id = _create(client, headers, **_card(settlement_account_id=checking_id))["id"]
    strangers_id = _create(client, register(client, "bruno@example.com"))["id"]

    missing = client.post("/api/v1/accounts", json=_card(), headers=headers)
    assert missing.json()["error"]["code"] == "ACCOUNT_SETTLEMENT_ACCOUNT_REQUIRED"

    for payload in (
        _card(settlement_account_id=card_id),
        _card(settlement_account_id=strangers_id),
        # Only a deferred card is settled from another account.
        {**ACCOUNT_PAYLOAD, "settlement_account_id": checking_id},
    ):
        response = client.post("/api/v1/accounts", json=payload, headers=headers)
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "ACCOUNT_SETTLEMENT_ACCOUNT_INVALID"


def test_an_account_that_settles_an_open_card_cannot_be_archived(client: TestClient) -> None:
    headers = register(client)
    checking_id = _create(client, headers)["id"]
    card_id = _create(client, headers, **_card(settlement_account_id=checking_id))["id"]
    url = f"/api/v1/accounts/{checking_id}"

    refused = client.delete(url, headers=headers)
    assert refused.status_code == 409
    error = refused.json()["error"]
    assert error["code"] == "ACCOUNT_SETTLES_CARDS"
    assert error["details"] == {"cards": [{"id": card_id, "name": "Carte différée"}]}
    assert client.get(f"{url}/overview", headers=headers).json()["account"]["archived"] is False

    # Once the card is archived, nothing open is settled from the account any more.
    assert client.delete(f"/api/v1/accounts/{card_id}", headers=headers).status_code == 204
    assert client.delete(url, headers=headers).status_code == 204


def test_the_bank_account_id_finds_its_account(client: TestClient) -> None:
    headers = register(client, "amelie@example.com")
    created = _create(client, headers, ofx_account_id=ACCTID)
    _create(client, headers, name="Livret A", ofx_account_id="0009999999")
    # A blank id identifies nothing, so it never claims the slot.
    assert _create(client, headers, name="Joint", ofx_account_id="   ")["ofx_account_id"] is None
    # The id belongs to its user: another may hold the same one.
    _create(client, register(client, "bruno@example.com"), ofx_account_id=ACCTID)
    client.delete(f"/api/v1/accounts/{created['id']}", headers=headers)

    def lookup(acctid: str) -> list[str]:
        response = client.get(
            "/api/v1/accounts", params={"ofx_account_id": acctid}, headers=headers
        )
        return [a["id"] for a in response.json()]

    # Archived or not, padded or not.
    assert lookup(f" {ACCTID} ") == [created["id"]]
    assert lookup("0000000000") == []


def test_a_bank_account_id_is_held_by_one_account_only(client: TestClient) -> None:
    headers = register(client)
    holder = _create(client, headers, ofx_account_id=ACCTID)
    other = _create(client, headers, name="Livret A")

    created = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, "ofx_account_id": ACCTID}, headers=headers
    )
    patched = client.patch(
        f"/api/v1/accounts/{other['id']}", json={"ofx_account_id": ACCTID}, headers=headers
    )
    for response in (created, patched):
        assert response.status_code == 409
        assert response.json()["error"]["code"] == "ACCOUNT_OFX_ID_TAKEN"
        assert response.json()["error"]["details"]["account_id"] == holder["id"]

    # Re-sending its own id, or leaving it out, keeps it.
    url = f"/api/v1/accounts/{holder['id']}"
    assert client.patch(url, json={"ofx_account_id": ACCTID}, headers=headers).status_code == 200
    renamed = client.patch(url, json={"name": "Joint"}, headers=headers)
    assert renamed.json()["ofx_account_id"] == ACCTID


@pytest.mark.today(date(2026, 2, 10))
def test_accounts_report_their_latest_transaction_import_and_month_change(
    client: TestClient,
) -> None:
    headers = register(client)
    active_id = _create(client, headers)["id"]
    quiet_id = _create(client, headers, name="Livret")["id"]
    ofx = b"""<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><CURDEF>EUR
<BANKACCTFROM><BANKID>30004<ACCTID>0001234567<ACCTTYPE>CHECKING</BANKACCTFROM>
<BANKTRANLIST>
<STMTTRN><TRNAMT>-12.40<DTPOSTED>20260131<FITID>P1<NAME>CB BOULANGERIE</STMTTRN>
<STMTTRN><TRNAMT>-8.00<DTPOSTED>20260201<FITID>P2<NAME>CB PRESSE</STMTTRN>
<STMTTRN><TRNAMT>30.00<DTPOSTED>20260205<FITID>P3<NAME>VIREMENT RECU</STMTTRN>
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>"""
    imported = client.post(
        "/api/v1/imports",
        headers=headers,
        data={"account_id": active_id},
        files={"file": ("releve.ofx", ofx, "application/octet-stream")},
    )
    assert imported.status_code == 201, imported.json()

    listed = {a["id"]: a for a in client.get("/api/v1/accounts", headers=headers).json()}
    overview = client.get(f"/api/v1/accounts/{active_id}/overview", headers=headers).json()
    single = overview["account"]

    assert listed[active_id]["last_transaction_date"] == "2026-02-05"
    assert single["last_transaction_date"] == "2026-02-05"
    assert listed[active_id]["month_change_minor"] == 2200
    assert listed[active_id]["last_import_at"] is not None
    assert listed[quiet_id]["last_transaction_date"] is None
    assert listed[quiet_id]["month_change_minor"] == 0
    assert listed[quiet_id]["last_import_at"] is None
