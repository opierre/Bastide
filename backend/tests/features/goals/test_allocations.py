"""Tests for the allocation ledger: the signed sum, what it does to a goal's status, and the
line it draws around itself — allocating money is bookkeeping, never a transaction.
"""

from fastapi.testclient import TestClient

from tests.features.goals.test_goals import (
    allocate,
    create_goal,
    list_goals,
    read_goal,
    register,
)

ACCOUNT_PAYLOAD = {
    "name": "Livret A",
    "type": "savings",
    "institution": "BNP Paribas",
    "opening_balance_minor": 2_210_000,
}


def list_allocations(client: TestClient, headers: dict[str, str], goal_id: str) -> list[dict]:
    response = client.get(f"/api/v1/goals/{goal_id}/allocations", headers=headers)
    assert response.status_code == 200, response.json()
    return list(response.json())


# --- the signed sum -------------------------------------------------------------------------


def test_progress_is_the_signed_sum_of_the_allocations(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=1_000_000)["id"]

    allocate(client, headers, goal_id, 30_000, "2026-03-01", "Virement mensuel")
    allocate(client, headers, goal_id, -15_000, "2026-03-12", "Réparation voiture")
    allocate(client, headers, goal_id, 30_000, "2026-04-01", "Virement mensuel")

    goal = read_goal(client, headers, goal_id)
    assert goal["progress_minor"] == 45_000
    assert goal["progress_pct"] == 0.045


def test_the_history_reads_newest_first(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers)["id"]
    allocate(client, headers, goal_id, 30_000, "2026-03-01")
    allocate(client, headers, goal_id, -15_000, "2026-03-12")
    allocate(client, headers, goal_id, 30_000, "2026-04-01")

    assert [line["allocated_on"] for line in list_allocations(client, headers, goal_id)] == [
        "2026-04-01",
        "2026-03-12",
        "2026-03-01",
    ]


# --- status ---------------------------------------------------------------------------------


def test_a_negative_allocation_takes_a_goal_back_out_of_reached(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    allocate(client, headers, goal_id, 400_000)
    assert read_goal(client, headers, goal_id)["status"] == "reached"

    allocate(client, headers, goal_id, -1)

    goal = read_goal(client, headers, goal_id)
    assert goal["status"] == "active"
    assert goal["progress_minor"] == 399_999


def test_deleting_an_allocation_recomputes_the_status(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    allocate(client, headers, goal_id, 300_000)
    mistyped = allocate(client, headers, goal_id, 100_000)["id"]
    assert read_goal(client, headers, goal_id)["status"] == "reached"

    response = client.delete(f"/api/v1/goals/{goal_id}/allocations/{mistyped}", headers=headers)

    assert response.status_code == 204
    goal = read_goal(client, headers, goal_id)
    assert goal["status"] == "active"
    assert goal["progress_minor"] == 300_000
    assert len(list_allocations(client, headers, goal_id)) == 1


# --- what a line may say -------------------------------------------------------------------


def test_a_line_of_nothing_or_an_oversized_note_is_refused(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers)["id"]

    for line in (
        {"amount_minor": 0, "allocated_on": "2026-05-01"},
        {"amount_minor": 10_000, "allocated_on": "2026-05-01", "note": "x" * 256},
    ):
        response = client.post(f"/api/v1/goals/{goal_id}/allocations", json=line, headers=headers)
        assert response.status_code == 422, line

    assert list_allocations(client, headers, goal_id) == []


def test_a_withdrawal_may_empty_the_envelope_but_not_overdraw_it(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=1_000_000)["id"]
    allocate(client, headers, goal_id, 50_000)

    response = client.post(
        f"/api/v1/goals/{goal_id}/allocations",
        json={"amount_minor": -50_001, "allocated_on": "2026-05-02"},
        headers=headers,
    )

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "GOAL_ALLOCATION_OVERDRAWN"
    assert read_goal(client, headers, goal_id)["progress_minor"] == 50_000

    allocate(client, headers, goal_id, -50_000, "2026-05-02")
    assert read_goal(client, headers, goal_id)["progress_minor"] == 0


def test_deleting_a_deposit_may_not_overdraw_the_envelope(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=1_000_000)["id"]
    deposit = allocate(client, headers, goal_id, 50_000)["id"]
    withdrawal = allocate(client, headers, goal_id, -50_000, "2026-05-02")["id"]

    response = client.delete(f"/api/v1/goals/{goal_id}/allocations/{deposit}", headers=headers)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "GOAL_ALLOCATION_OVERDRAWN"
    assert read_goal(client, headers, goal_id)["progress_minor"] == 0

    url = f"/api/v1/goals/{goal_id}/allocations"
    assert client.delete(f"{url}/{withdrawal}", headers=headers).status_code == 204
    assert client.delete(f"{url}/{deposit}", headers=headers).status_code == 204
    assert read_goal(client, headers, goal_id)["progress_minor"] == 0


# --- over-allocation ------------------------------------------------------------------------


def test_over_allocating_is_accepted_and_reported_unclamped(client: TestClient) -> None:
    """Over-allocation is a warning the UI draws, never an error the API raises: the backend
    has no basis for deciding which money is savings."""
    headers = register(client)
    client.post("/api/v1/accounts", json=ACCOUNT_PAYLOAD, headers=headers)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]

    allocate(client, headers, goal_id, 600_000)

    goal = read_goal(client, headers, goal_id)
    assert goal["progress_minor"] == 600_000
    assert goal["progress_pct"] == 1.5
    assert goal["status"] == "reached"


def test_an_allocation_past_the_money_cap_is_refused(client: TestClient) -> None:
    """Capping each line keeps the ledger's sum inside SQLite's 64-bit integers, so the goals
    list can always be read back."""
    headers = register(client)
    goal_id = create_goal(client, headers)["id"]
    allocate(client, headers, goal_id, 10**15)
    allocate(client, headers, goal_id, -(10**15))

    for amount in (10**15 + 1, -(10**15) - 1, 2**62 + 2**61):
        response = client.post(
            f"/api/v1/goals/{goal_id}/allocations",
            json={"amount_minor": amount, "allocated_on": "2026-05-01"},
            headers=headers,
        )
        assert response.status_code == 422, amount

    assert read_goal(client, headers, goal_id)["progress_minor"] == 0
    assert len(list_goals(client, headers)) == 1


def test_allocations_across_goals_may_exceed_the_savings_balance(client: TestClient) -> None:
    headers = register(client)
    client.post("/api/v1/accounts", json=ACCOUNT_PAYLOAD, headers=headers)
    first = create_goal(client, headers, name="Fonds d'urgence", target_minor=2_000_000)["id"]
    second = create_goal(client, headers, name="Voyage Japon", target_minor=2_000_000)["id"]

    allocate(client, headers, first, 1_500_000)
    allocate(client, headers, second, 1_500_000)

    assert sum(goal["progress_minor"] for goal in list_goals(client, headers)) == 3_000_000


# --- the line around the feature ------------------------------------------------------------


def test_allocating_writes_no_transaction_and_moves_no_balance(client: TestClient) -> None:
    headers = register(client)
    account = client.post("/api/v1/accounts", json=ACCOUNT_PAYLOAD, headers=headers).json()
    goal_id = create_goal(client, headers)["id"]

    allocate(client, headers, goal_id, 30_000)
    allocate(client, headers, goal_id, -15_000)

    assert client.get("/api/v1/transactions", headers=headers).json()["items"] == []
    unchanged = client.get(f"/api/v1/accounts/{account['id']}/overview", headers=headers).json()[
        "account"
    ]
    assert unchanged["balance_minor"] == ACCOUNT_PAYLOAD["opening_balance_minor"]


# --- user scoping ---------------------------------------------------------------------------


def test_another_users_goal_takes_no_allocations(client: TestClient) -> None:
    owner = register(client)
    other = register(client, email="bruno@example.com")
    goal_id = create_goal(client, owner)["id"]
    allocation_id = allocate(client, owner, goal_id, 30_000)["id"]

    for method, url, payload in (
        ("GET", f"/api/v1/goals/{goal_id}/allocations", None),
        (
            "POST",
            f"/api/v1/goals/{goal_id}/allocations",
            {"amount_minor": 1, "allocated_on": "2026-05-01"},
        ),
        ("DELETE", f"/api/v1/goals/{goal_id}/allocations/{allocation_id}", None),
    ):
        response = client.request(method, url, json=payload, headers=other)
        assert response.status_code == 404, url
        assert response.json()["error"]["code"] == "GOAL_NOT_FOUND"


def test_an_allocation_of_another_goal_is_not_found(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, name="Fonds d'urgence")["id"]
    other_goal_id = create_goal(client, headers, name="Voyage Japon")["id"]
    allocation_id = allocate(client, headers, other_goal_id, 30_000)["id"]

    response = client.delete(
        f"/api/v1/goals/{goal_id}/allocations/{allocation_id}", headers=headers
    )

    assert response.status_code == 404
    assert response.json()["error"]["code"] == "GOAL_ALLOCATION_NOT_FOUND"
