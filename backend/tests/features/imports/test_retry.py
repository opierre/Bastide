"""Retrying a file whose import failed: it is parsed again, not answered from the old batch."""

from fastapi.testclient import TestClient

from tests.api import register
from tests.factories import create_account

BROKEN = b"this is not an OFX statement"


def _upload(client: TestClient, headers: dict[str, str], account_id: str, raw: bytes) -> dict:
    response = client.post(
        "/api/v1/imports",
        headers=headers,
        data={"account_id": account_id},
        files={"file": ("broken.ofx", raw, "application/octet-stream")},
    )
    assert response.status_code == 201
    return response.json()


def test_a_file_that_failed_is_parsed_again_on_retry(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    first = _upload(client, headers, account_id, BROKEN)
    retry = _upload(client, headers, account_id, BROKEN)

    assert (first["status"], retry["status"]) == ("failed", "failed")
    assert retry["id"] != first["id"]
    history = client.get("/api/v1/imports", headers=headers).json()
    assert [batch["id"] for batch in history] == [retry["id"]]
