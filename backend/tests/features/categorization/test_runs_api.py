"""AI categorization runs, through their endpoints, with the inference runtime stubbed.

A run is accepted (202), executed in the background by a hand-driven launcher, then polled.
"""

from datetime import UTC, datetime

import pytest
from fastapi.testclient import TestClient

from app.core.db import SessionFactory
from app.features.categorization.repository import new_run
from app.features.categorization.runner import ORPHANED_RUN_MESSAGE
from app.features.categorization.service import BATCH_SIZE
from app.features.inference.client import InferenceUnavailable
from tests.api import register as _register
from tests.features.categorization.conftest import (
    GROCERIES_ID,
    SALARY_ID,
    Ledger,
    StubRuntime,
    assign_all,
    seed_ledger,
)
from tests.runs import RunLauncherSpy

RUNS = "/api/v1/categorization/runs"
WS = "/api/v1/runs/ws"
UNCATEGORIZED = ("uncategorized", True)

RUN_FIELDS = {
    "id",
    "account_id",
    "import_batch_id",
    "trigger",
    "status",
    "model_tag",
    "total_count",
    "processed_count",
    "assigned_count",
    "deferred_count",
    "failed_count",
    "error_message",
    "started_at",
    "finished_at",
    "created_at",
}


def _me(client: TestClient, headers: dict[str, str]) -> str:
    return client.get("/api/v1/auth/me", headers=headers).json()["user"]["id"]


def _seed(
    api_session_factory: SessionFactory,
    client: TestClient,
    headers: dict[str, str],
    row_count: int = 3,
    rows: list[tuple[str, str, bool]] | None = None,
    model_tag: str | None = "stub-model",
) -> Ledger:
    """Give a registered user an account with uncategorised transactions (or ``rows``)."""
    return seed_ledger(
        api_session_factory,
        rows or [(f"CARREFOUR {index}", *UNCATEGORIZED) for index in range(row_count)],
        user_id=_me(client, headers),
        model_tag=model_tag,
    )


def _row(client: TestClient, headers: dict[str, str], transaction_id: str) -> dict:
    return client.get(f"/api/v1/transactions/{transaction_id}", headers=headers).json()


def _run(
    client: TestClient, headers: dict[str, str], launcher: RunLauncherSpy, scope: str = "pending"
) -> dict:
    accepted = client.post(RUNS, json={"scope": scope}, headers=headers)
    assert accepted.status_code == 202, accepted.json()
    launcher.drain()
    return client.get(f"{RUNS}/{accepted.json()['id']}", headers=headers).json()


# --- what a run does to the rows -------------------------------------------------------------


@pytest.mark.parametrize(
    ("threshold", "confidence", "assigned"),
    [
        (0.8, 0.95, True),
        # The threshold itself assigns; just below it defers to the review queue.
        (0.8, 0.8, True),
        (0.8, 0.79, False),
        # The threshold is the user's setting, not a constant.
        (0.6, 0.7, True),
    ],
)
def test_a_run_files_confident_rows_and_leaves_the_rest_for_review(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
    threshold: float,
    confidence: float,
    assigned: bool,
) -> None:
    headers = _register(client)
    ledger = _seed(api_session_factory, client, headers, row_count=2)
    client.patch("/api/v1/settings", json={"confidence_threshold": threshold}, headers=headers)
    runtime.default = assign_all(2, confidence=confidence)

    run = _run(client, headers, launcher)

    assert run["status"] == "success"
    assert (run["processed_count"], run["failed_count"]) == (2, 0)
    assert (run["assigned_count"], run["deferred_count"]) == ((2, 0) if assigned else (0, 2))
    assert run["model_tag"] == "stub-model"
    assert run["started_at"] is not None and run["finished_at"] is not None
    row = _row(client, headers, ledger.transaction_ids[0])
    if assigned:
        assert row["category"]["id"] == GROCERIES_ID
        assert (row["categorization_source"], row["needs_review"]) == ("model", False)
        assert row["categorization_confidence"] == confidence
    else:
        assert (row["category"], row["categorization_source"], row["needs_review"]) == (
            None,
            "uncategorized",
            True,
        )
    # Money is never touched by a run.
    assert isinstance(row["amount_minor"], int)


def test_a_run_never_touches_rows_the_user_or_a_rule_filed(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    ledger = _seed(
        api_session_factory,
        client,
        headers,
        rows=[
            ("CARREFOUR", *UNCATEGORIZED),
            ("SALAIRE", "user", False),
            ("NETFLIX", "rule", False),
            ("EDF", "model", False),
        ],
    )
    runtime.default = assign_all(2)

    pending = _run(client, headers, launcher)
    everything = _run(client, headers, launcher, scope="all")

    # « pending » takes the uncategorised row; « all » re-asks about the model's rows too.
    assert (pending["total_count"], everything["total_count"]) == (1, 2)
    for index, source in ((1, "user"), (2, "rule")):
        untouched = _row(client, headers, ledger.transaction_ids[index])
        assert (untouched["categorization_source"], untouched["category"]["id"]) == (
            source,
            SALARY_ID,
        )


def test_a_run_keeps_a_category_the_user_picked_while_the_model_answered(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    ledger = _seed(api_session_factory, client, headers, row_count=2)
    runtime.default = assign_all(2)
    picked, other = ledger.transaction_ids

    client.post(RUNS, json={"scope": "pending"}, headers=headers)
    # The user files a row of the batch while the model is still answering about it.
    runtime.on_call.append(
        lambda _: client.patch(
            f"/api/v1/transactions/{picked}", json={"category_id": SALARY_ID}, headers=headers
        )
    )
    launcher.drain()

    row = _row(client, headers, picked)
    assert (row["categorization_source"], row["category"]["id"]) == ("user", SALARY_ID)
    assert _row(client, headers, other)["categorization_source"] == "model"


@pytest.mark.parametrize("refiled_by", ["user", "rule"])
def test_refiling_a_model_row_drops_the_models_confidence(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
    refiled_by: str,
) -> None:
    headers = _register(client)
    ledger = _seed(api_session_factory, client, headers, row_count=1)
    runtime.default = assign_all(1, confidence=0.9)
    _run(client, headers, launcher)
    transaction_id = ledger.transaction_ids[0]
    assert _row(client, headers, transaction_id)["categorization_confidence"] == 0.9

    if refiled_by == "user":
        response = client.patch(
            f"/api/v1/transactions/{transaction_id}",
            json={"category_id": SALARY_ID},
            headers=headers,
        )
        assert response.status_code == 200
    else:
        rule = {
            "priority": 1,
            "match_field": "description_clean",
            "match_type": "contains",
            "pattern": "CARREFOUR",
            "category_id": SALARY_ID,
            "enabled": True,
        }
        assert client.post("/api/v1/rules", json=rule, headers=headers).status_code == 201
        applied = client.post("/api/v1/rules/apply", json={}, headers=headers)
        assert applied.json()["recategorized_count"] == 1

    row = _row(client, headers, transaction_id)
    assert (row["categorization_source"], row["category"]["id"]) == (refiled_by, SALARY_ID)
    assert row["categorization_confidence"] is None


@pytest.mark.parametrize(
    ("replies", "rows", "status", "counts"),
    [
        # The runtime is down for the whole run: failed, and nothing written.
        ([InferenceUnavailable("nothing is listening")] * 2, 2, "failed", (0, 0, 2)),
        # Down after a first batch: partial, keeping what the first batch placed.
        (
            [assign_all(BATCH_SIZE), InferenceUnavailable("it went away")],
            BATCH_SIZE + 2,
            "partial",
            (BATCH_SIZE, 0, 2),
        ),
        # A reply nobody can parse defers the rows rather than aborting the run.
        (["I'm afraid I can't do that."], 2, "success", (0, 2, 0)),
    ],
)
def test_a_run_survives_a_runtime_that_fails_or_answers_nonsense(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
    replies: list,
    rows: int,
    status: str,
    counts: tuple[int, int, int],
) -> None:
    headers = _register(client)
    ledger = _seed(api_session_factory, client, headers, row_count=rows)
    runtime.replies = list(replies)

    run = _run(client, headers, launcher)

    assert run["status"] == status
    assert (run["assigned_count"], run["deferred_count"], run["failed_count"]) == counts
    assert run["processed_count"] == rows
    assert (run["error_message"] is not None) == (status == "failed")
    last = _row(client, headers, ledger.transaction_ids[-1])
    assert (last["categorization_source"], last["needs_review"]) == UNCATEGORIZED


_ONE = '{"suggestions": [{"index": 0, "category_id": "cat-salary", "confidence": 0.9}]}'


@pytest.mark.parametrize(
    ("reply", "assigned"),
    [
        # Models wrap their JSON: a fence, prose around it, or a bare array.
        ("```json\n" + _ONE + "\n```", True),
        ("Sure! Here are the categories:\n" + _ONE + "\nHope that helps.", True),
        ('[{"index": 0, "category_id": "cat-salary", "confidence": 0.9}]', True),
        # A truncated reply, an invented category or an out-of-range confidence is no answer.
        ('{"suggestions": [{"index": 0, "category_id": "cat-sal', False),
        (
            '{"suggestions": [{"index": 0, "category_id": "cat-invented", "confidence": 0.9}]}',
            False,
        ),
        ('{"suggestions": [{"index": 0, "category_id": "cat-salary", "confidence": 1.7}]}', False),
    ],
)
def test_a_run_reads_the_reply_shapes_models_send(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
    reply: str,
    assigned: bool,
) -> None:
    headers = _register(client)
    ledger = _seed(api_session_factory, client, headers, row_count=1)
    runtime.default = reply

    run = _run(client, headers, launcher)

    assert run["status"] == "success"
    assert (run["assigned_count"], run["deferred_count"]) == ((1, 0) if assigned else (0, 1))
    row = _row(client, headers, ledger.transaction_ids[0])
    assert (row["category"] or {}).get("id") == (SALARY_ID if assigned else None)


@pytest.mark.parametrize(("row_count", "model_tag"), [(2, None), (0, "stub-model")])
def test_a_run_with_no_model_or_no_rows_never_calls_the_runtime(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
    row_count: int,
    model_tag: str | None,
) -> None:
    headers = _register(client)
    _seed(api_session_factory, client, headers, row_count=row_count, model_tag=model_tag)

    run = _run(client, headers, launcher)

    assert runtime.calls == []
    assert run["status"] == "success"
    assert (run["assigned_count"], run["deferred_count"]) == (0, row_count)


# --- the run lifecycle -----------------------------------------------------------------------


def test_a_run_is_accepted_then_executed_in_the_background(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    _seed(api_session_factory, client, headers)
    runtime.default = assign_all(3)

    response = client.post(RUNS, json={"scope": "pending"}, headers=headers)

    assert response.status_code == 202
    body = response.json()
    assert set(body) == RUN_FIELDS
    # Accepted, not done: the counts are what the run intends, not what it achieved.
    assert (body["status"], body["trigger"]) == ("pending", "manual")
    assert (body["total_count"], body["processed_count"]) == (3, 0)
    assert body["started_at"] is None
    assert launcher.drain() == 1
    polled = client.get(f"{RUNS}/{body['id']}", headers=headers).json()
    assert (polled["status"], polled["assigned_count"]) == ("success", 3)


def test_one_run_at_a_time_per_user(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    alice = _register(client, "alice@example.com")
    bob = _register(client, "bob@example.com")
    _seed(api_session_factory, client, alice)
    _seed(api_session_factory, client, bob)
    runtime.default = assign_all(3)

    first = client.post(RUNS, json={"scope": "pending"}, headers=alice).json()
    second = client.post(RUNS, json={"scope": "pending"}, headers=alice)
    bobs = client.post(RUNS, json={"scope": "pending"}, headers=bob)

    # A second run returns the one in flight; another user is not blocked.
    assert (second.status_code, second.json()["id"]) == (202, first["id"])
    assert bobs.status_code == 202
    assert bobs.json()["id"] != first["id"]
    assert len(launcher.pending) == 2
    launcher.drain()
    # Once it finished, a new run is accepted.
    third = client.post(RUNS, json={"scope": "all"}, headers=alice).json()
    assert third["id"] != first["id"]
    launcher.discard()


def test_a_run_in_flight_can_be_cancelled_but_not_a_finished_one(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    ledger = _seed(api_session_factory, client, headers)
    runtime.default = assign_all(3)

    accepted = client.post(RUNS, json={"scope": "pending"}, headers=headers).json()
    cancelled = client.post(f"{RUNS}/{accepted['id']}/cancel", headers=headers)
    assert cancelled.json()["status"] == "cancelled"
    assert cancelled.json()["finished_at"] is not None
    # The executor, when it does get its turn, never asks the runtime anything.
    launcher.drain()
    assert runtime.calls == []
    assert _row(client, headers, ledger.transaction_ids[0])["needs_review"] is True

    finished = _run(client, headers, launcher)
    refused = client.post(f"{RUNS}/{finished['id']}/cancel", headers=headers)
    assert refused.status_code == 409
    assert refused.json()["error"]["code"] == "CATEGORIZATION_RUN_NOT_CANCELLABLE"
    assert client.get(f"{RUNS}/{finished['id']}", headers=headers).json()["status"] == "success"


def test_a_run_cancelled_during_its_last_batch_stays_cancelled(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    _seed(api_session_factory, client, headers)
    runtime.default = assign_all(3)

    with client.websocket_connect(WS, headers=headers) as socket:
        socket.receive_json()
        run = client.post(RUNS, json={"scope": "pending"}, headers=headers).json()
        # The user cancels while the model is still answering the run's only batch.
        runtime.on_call.append(lambda _: client.post(f"{RUNS}/{run['id']}/cancel", headers=headers))
        launcher.drain()
        runtime.on_call.clear()
        # A second run marks the end of the first one's events.
        _seed(api_session_factory, client, headers)
        second = client.post(RUNS, json={"scope": "pending"}, headers=headers).json()
        launcher.drain()

        events = [socket.receive_json()["event"] for _ in range(3)]

    assert [(event["run_id"], event["event"]) for event in events] == [
        (run["id"], "started"),
        (run["id"], "cancelled"),
        (second["id"], "started"),
    ]
    assert client.get(f"{RUNS}/{run['id']}", headers=headers).json()["status"] == "cancelled"


def _seed_run(api_session_factory: SessionFactory, user_id: str, status: str) -> str:
    """Write a run row in ``status``, as a previous process would have left it."""
    run = new_run(
        user_id,
        trigger="manual",
        account_id=None,
        import_batch_id=None,
        model_tag="stub-model",
        total_count=3,
    )
    run.status = status
    if status != "pending":
        run.started_at = datetime(2026, 7, 2, 9, 0, tzinfo=UTC)
    if status not in ("pending", "running"):
        run.finished_at = datetime(2026, 7, 2, 9, 5, tzinfo=UTC)
    run_id = run.id
    db = api_session_factory()
    try:
        db.add(run)
        db.commit()
    finally:
        db.close()
    return run_id


def _restart(client: TestClient) -> None:
    """Run the app's startup again on the same database, as a relaunch after a crash would."""
    with TestClient(client.app):
        pass


@pytest.mark.parametrize("status", ["pending", "running"])
def test_a_run_orphaned_by_a_crash_is_failed_at_startup(
    client: TestClient, api_session_factory: SessionFactory, status: str
) -> None:
    headers = _register(client)
    run_id = _seed_run(api_session_factory, _me(client, headers), status)

    _restart(client)

    run = client.get(f"{RUNS}/{run_id}", headers=headers).json()
    assert run["status"] == "failed"
    assert run["error_message"] == ORPHANED_RUN_MESSAGE
    assert run["finished_at"] is not None


@pytest.mark.parametrize("status", ["success", "partial", "failed", "cancelled"])
def test_a_finished_run_is_left_untouched_at_startup(
    client: TestClient, api_session_factory: SessionFactory, status: str
) -> None:
    headers = _register(client)
    run_id = _seed_run(api_session_factory, _me(client, headers), status)
    # An orphan beside it shows the reconciliation did run.
    orphan_id = _seed_run(api_session_factory, _me(client, headers), "running")
    before = client.get(f"{RUNS}/{run_id}", headers=headers).json()

    _restart(client)

    assert client.get(f"{RUNS}/{run_id}", headers=headers).json() == before
    assert client.get(f"{RUNS}/{orphan_id}", headers=headers).json()["status"] == "failed"


def test_runs_are_user_scoped(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    alice = _register(client, "alice@example.com")
    bob = _register(client, "bob@example.com")
    _seed(api_session_factory, client, alice)
    bobs_ledger = _seed(api_session_factory, client, bob)

    alices_run = client.post(RUNS, json={"scope": "pending"}, headers=alice).json()
    on_bobs_account = client.post(
        RUNS, json={"scope": "pending", "account_id": bobs_ledger.account_id}, headers=alice
    )

    assert client.get(f"{RUNS}/{alices_run['id']}", headers=bob).status_code == 404
    assert client.post(f"{RUNS}/{alices_run['id']}/cancel", headers=bob).status_code == 404
    assert client.get(f"{RUNS}/does-not-exist", headers=alice).json()["error"]["code"] == (
        "CATEGORIZATION_RUN_NOT_FOUND"
    )
    assert on_bobs_account.json()["error"]["code"] == "ACCOUNT_NOT_FOUND"
    launcher.discard()


def test_an_unknown_scope_is_rejected(
    client: TestClient, launcher: RunLauncherSpy, runtime: StubRuntime
) -> None:
    headers = _register(client)

    assert client.post(RUNS, json={"scope": "everything"}, headers=headers).status_code == 422
    assert client.post(RUNS, json={}, headers=headers).status_code == 422
