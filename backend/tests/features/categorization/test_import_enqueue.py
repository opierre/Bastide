"""Tests for the run an import enqueues — and, more importantly, for when it enqueues none.

The load-bearing assertion in this file is the negative one: with AI switched off, an import
must be indistinguishable from a rules-only import, as if the model did not exist.
"""

from pathlib import Path

import httpx
from fastapi.testclient import TestClient

from app.core.db import SessionFactory
from app.features.inference.client import InferenceUnavailable
from tests.api import register as _register
from tests.factories import create_account
from tests.features.categorization.conftest import (
    GROCERIES_ID,
    StubRuntime,
    assign_all,
    seed_categories,
)
from tests.runs import RunLauncherSpy

FIXTURES = Path(__file__).resolve().parent.parent.parent / "fixtures" / "imports"
RUNS = "/api/v1/categorization/runs"
WS = "/api/v1/runs/ws"


def _enable_ai(client: TestClient, headers: dict[str, str]) -> None:
    client.patch(
        "/api/v1/settings",
        json={"ai_enabled": True, "model_tag": "stub-model"},
        headers=headers,
    )


def _upload(
    client: TestClient,
    headers: dict[str, str],
    account_id: str,
    filename: str = "sample_sgml.ofx",
) -> httpx.Response:
    with (FIXTURES / filename).open("rb") as handle:
        return client.post(
            "/api/v1/imports",
            headers=headers,
            data={"account_id": account_id},
            files={"file": (filename, handle, "application/octet-stream")},
        )


def _run_queued(client: TestClient, headers: dict[str, str], launcher: RunLauncherSpy) -> dict:
    """Run the one queued run, learning its id from the socket as the app does, and read it."""
    with client.websocket_connect(WS, headers=headers) as socket:
        assert socket.receive_json()["runs"] == []
        assert launcher.drain() == 1
        run_id = socket.receive_json()["event"]["run_id"]
    return client.get(f"{RUNS}/{run_id}", headers=headers).json()


def _uncategorized_ids(client: TestClient, headers: dict[str, str]) -> list[str]:
    rows = client.get("/api/v1/transactions", headers=headers).json()["items"]
    return [row["id"] for row in rows if row["categorization_source"] == "uncategorized"]


def test_ai_disabled_creates_no_run_and_leaves_the_import_response_unchanged(
    client: TestClient, launcher: RunLauncherSpy, runtime: StubRuntime
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)

    response = _upload(client, headers, account_id)

    assert response.status_code == 201
    assert response.json()["status"] == "success"
    assert response.json()["new_count"] == 2
    assert response.json()["categorization_run_id"] is None
    # Do nothing at all: no scheduled run, no runtime contact.
    assert launcher.pending == []
    assert runtime.calls == []


def test_the_enqueued_run_categorizes_the_rows_the_import_left_for_review(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _enable_ai(client, headers)
    seed_categories(api_session_factory)
    imported = _upload(client, headers, account_id)
    pending_ids = _uncategorized_ids(client, headers)
    runtime.default = assign_all(len(pending_ids))

    # The import returned without waiting for a single token.
    assert runtime.calls == []
    run = _run_queued(client, headers, launcher)
    assert run["id"] == imported.json()["categorization_run_id"]
    assert run["trigger"] == "import"
    assert run["import_batch_id"] == imported.json()["id"]
    assert run["account_id"] == account_id
    assert run["status"] == "success"
    assert run["assigned_count"] == len(pending_ids)
    row = client.get(f"/api/v1/transactions/{pending_ids[0]}", headers=headers).json()
    assert (row["categorization_source"], row["needs_review"]) == ("model", False)
    assert row["category"]["id"] == GROCERIES_ID


def test_an_import_still_succeeds_when_the_runtime_is_down_and_the_run_ends_failed(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _enable_ai(client, headers)
    runtime.default = InferenceUnavailable("nothing is listening on 11434")

    imported = _upload(client, headers, account_id)
    pending_ids = _uncategorized_ids(client, headers)
    run = _run_queued(client, headers, launcher)

    # The import is untouched by the runtime's absence — that is the whole point.
    assert imported.status_code == 201
    assert imported.json()["status"] == "success"
    assert imported.json()["new_count"] == 2

    assert run["status"] == "failed"
    assert run["error_message"] is not None
    assert run["assigned_count"] == 0
    # And the rows stay exactly where rules left them: in the review queue.
    row = client.get(f"/api/v1/transactions/{pending_ids[0]}", headers=headers).json()
    assert row["needs_review"] is True


def test_an_import_with_nothing_new_or_a_run_in_flight_enqueues_nothing(
    client: TestClient, launcher: RunLauncherSpy, runtime: StubRuntime
) -> None:
    headers = _register(client)
    account_id = create_account(client, headers)
    _enable_ai(client, headers)
    first = _upload(client, headers, account_id)

    # A run is in flight: a second import joins it rather than starting another.
    later = _upload(client, headers, account_id, filename="sample_sgml_later_month.ofx")
    assert later.status_code == 201
    assert later.json()["categorization_run_id"] == first.json()["categorization_run_id"]
    assert len(launcher.pending) == 1
    launcher.discard()

    # An identical file is a no-op returning the first batch; a failed one has no rows.
    again = _upload(client, headers, account_id)
    broken = client.post(
        "/api/v1/imports",
        headers=headers,
        data={"account_id": account_id},
        files={"file": ("broken.ofx", b"this is not an OFX file", "application/octet-stream")},
    )
    assert again.json()["id"] == first.json()["id"]
    assert broken.json()["status"] == "failed"
    assert again.json()["categorization_run_id"] is None
    assert broken.json()["categorization_run_id"] is None
    assert launcher.pending == []
