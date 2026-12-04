"""A run scoped to an account with `include_linked_cards` reads that account's review queue.

The review queue for an account lists its linked cards' rows too, and a run started from that
queue must take exactly those rows: the same linked-card definition on both sides.
"""

from fastapi.testclient import TestClient

from app.core.db import SessionFactory
from app.features.accounts.models import Account
from tests.api import register as _register
from tests.features.categorization.conftest import (
    Ledger,
    StubRuntime,
    assign_all,
    seed_ledger,
)
from tests.runs import RunLauncherSpy

RUNS = "/api/v1/categorization/runs"
TRANSACTIONS = "/api/v1/transactions"


def _pending(count: int, prefix: str = "CAFE DU PORT") -> list[tuple[str, str, bool]]:
    return [(f"{prefix} {index}", "uncategorized", True) for index in range(count)]


def _make_card(
    session_factory: SessionFactory,
    ledger: Ledger,
    settled_on: str | None,
    *,
    archived: bool = False,
) -> None:
    """Turn ``ledger``'s account into a deferred card settled on ``settled_on``."""
    db = session_factory()
    try:
        card = db.get(Account, ledger.account_id)
        assert card is not None
        card.type = "deferred_card"
        card.settlement_account_id = settled_on
        card.archived = archived
        db.commit()
    finally:
        db.close()


def test_the_runs_input_is_exactly_the_accounts_review_queue(
    client: TestClient,
    api_session_factory: SessionFactory,
    launcher: RunLauncherSpy,
    runtime: StubRuntime,
) -> None:
    headers = _register(client)
    user_id = client.get("/api/v1/auth/me", headers=headers).json()["user"]["id"]
    checking = seed_ledger(
        api_session_factory,
        [*_pending(2), ("SALAIRE", "user", False), ("NETFLIX", "rule", False)],
        user_id=user_id,
    )
    card = seed_ledger(
        api_session_factory,
        [*_pending(2, "CARTE X4821"), ("BOULANGERIE", "user", False)],
        user_id=user_id,
    )
    _make_card(api_session_factory, card, checking.account_id)
    archived = seed_ledger(api_session_factory, _pending(1, "OLD CARD"), user_id=user_id)
    _make_card(api_session_factory, archived, checking.account_id, archived=True)

    queue = client.get(
        TRANSACTIONS,
        params={
            "account_id": checking.account_id,
            "needs_review": "true",
            "include_linked_cards": "true",
        },
        headers=headers,
    ).json()
    alone = client.post(
        RUNS, json={"scope": "pending", "account_id": checking.account_id}, headers=headers
    )
    launcher.discard()
    client.post(f"{RUNS}/{alone.json()['id']}/cancel", headers=headers)
    runtime.default = assign_all(4)
    run = client.post(
        RUNS,
        json={
            "scope": "pending",
            "account_id": checking.account_id,
            "include_linked_cards": True,
        },
        headers=headers,
    )
    launcher.drain()

    # Without the option the run keeps to the account; with it, to the live linked cards too.
    assert alone.json()["total_count"] == 2
    queue_ids = {item["id"] for item in queue["items"]}
    assert queue_ids == set(checking.transaction_ids[:2]) | set(card.transaction_ids[:2])
    assert run.json()["total_count"] == queue["total"] == 4
    filed = {
        item["id"]
        for item in client.get(TRANSACTIONS, headers=headers).json()["items"]
        if item["categorization_source"] == "model"
    }
    assert filed == queue_ids
