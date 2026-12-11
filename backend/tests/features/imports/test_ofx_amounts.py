"""Importing OFX amounts: the decimal comma some banks emit, and values that aren't usable."""

from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from tests.api import register
from tests.factories import create_account

FIXTURES = Path(__file__).resolve().parent.parent.parent / "fixtures" / "imports"


def _upload(client: TestClient, headers: dict[str, str], account_id: str, raw: bytes):
    return client.post(
        "/api/v1/imports",
        headers=headers,
        data={"account_id": account_id},
        files={"file": ("releve.ofx", raw, "application/octet-stream")},
    )


def test_decimal_comma_amounts_import_as_minor_units(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    response = _upload(
        client, headers, account_id, (FIXTURES / "sample_sgml_decimal_comma.ofx").read_bytes()
    )

    assert response.status_code == 201
    assert response.json()["status"] == "success"
    items = client.get(
        "/api/v1/transactions", params={"account_id": account_id}, headers=headers
    ).json()["items"]
    assert sorted(row["amount_minor"] for row in items) == [-1_250, 25_005]
    # LEDGERBAL declares 1 237,55 after +237,55 of movement: the account opened at 1 000.00.
    account = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()[
        "account"
    ]
    assert (account["opening_balance_minor"], account["balance_minor"]) == (100_000, 123_755)


# 1E30 is past the decimal precision; 1E20 parses but is past what an amount may hold.
@pytest.mark.parametrize("amount", ["NaN", "Infinity", "-Infinity", "sNaN", "1E30", "-1E20"])
def test_an_unusable_amount_records_a_failed_batch(client: TestClient, amount: str) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    raw = f"<OFX><STMTTRN><DTPOSTED>20240410<TRNAMT>{amount}<NAME>TEST</STMTTRN></OFX>"

    response = _upload(client, headers, account_id, raw.encode())

    assert response.status_code == 201
    body = response.json()
    assert body["status"] == "failed"
    assert body["error_message"]
    assert (body["transaction_count"], body["new_count"]) == (0, 0)


@pytest.mark.parametrize("balance", ["1E30", "1E20"])
def test_an_unusable_declared_balance_imports_without_it(client: TestClient, balance: str) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    raw = (
        "<OFX><STMTTRN><DTPOSTED>20240410<TRNAMT>-12.50<NAME>CAFE DU PORT</STMTTRN>"
        f"<LEDGERBAL><BALAMT>{balance}<DTASOF>20240430</LEDGERBAL></OFX>"
    )

    response = _upload(client, headers, account_id, raw.encode())

    assert response.status_code == 201
    assert response.json()["status"] == "success"
    account = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()[
        "account"
    ]
    # No balance declared: the typed opening balance stays.
    assert (account["opening_balance_minor"], account["balance_minor"]) == (100_000, 98_750)
