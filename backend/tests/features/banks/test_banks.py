"""The bank lookup endpoint: a statement's bank code to the bank's name."""

import pytest
from fastapi.testclient import TestClient

from tests.api import register


@pytest.mark.parametrize(
    ("bank_code", "expected"),
    [
        ("30004", [{"bank_code": "30004", "name": "BNP Paribas"}]),
        # Regional Crédit Agricole banks follow a 1xxxx…06 pattern, not a listed code.
        ("13306", [{"bank_code": "13306", "name": "Crédit Agricole"}]),
        # A BANKID can carry the branch or a whole RIB after the bank code.
        ("30004 00001 12345678901", [{"bank_code": "30004", "name": "BNP Paribas"}]),
        # A miss is an ordinary outcome of a guess, not a client error.
        ("99999", []),
        ("BOURSORAMA", []),
    ],
)
def test_lookup_bank_resolves_a_bank_code(
    client: TestClient, bank_code: str, expected: list[dict[str, str]]
) -> None:
    headers = register(client)

    response = client.get("/api/v1/banks", params={"bank_code": bank_code}, headers=headers)

    assert response.status_code == 200
    assert response.json() == expected
