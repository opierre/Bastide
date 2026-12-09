"""Tests for the goals surface: CRUD, validation, archiving, deleting, and user scoping.

What is at stake here is that a goal stays a *virtual envelope*: it carries no account, its
progress is derived rather than stored, archiving keeps its history, and deleting one takes
only its own history with it, never an account or a transaction.
"""

from fastapi.testclient import TestClient

from tests.api import register

GOAL_PAYLOAD = {
    "name": "Fonds d'urgence",
    "target_minor": 1_000_000,
}


def create_goal(client: TestClient, headers: dict[str, str], **overrides: object) -> dict:
    """Create a goal and return it."""
    response = client.post("/api/v1/goals", json={**GOAL_PAYLOAD, **overrides}, headers=headers)
    assert response.status_code == 201, response.json()
    return dict(response.json())


def list_goals(client: TestClient, headers: dict[str, str], **params: str) -> list[dict]:
    response = client.get("/api/v1/goals", params=params, headers=headers)
    assert response.status_code == 200, response.json()
    return list(response.json())


def archive_goal(client: TestClient, headers: dict[str, str], goal_id: str) -> None:
    """Archive a goal the way the panel does, by patching its status."""
    response = client.patch(
        f"/api/v1/goals/{goal_id}", json={"status": "archived"}, headers=headers
    )
    assert response.status_code == 200, response.json()


def allocate(
    client: TestClient,
    headers: dict[str, str],
    goal_id: str,
    amount_minor: int,
    allocated_on: str = "2026-05-01",
    note: str | None = None,
) -> dict:
    """Append one signed line to a goal's ledger and return it."""
    response = client.post(
        f"/api/v1/goals/{goal_id}/allocations",
        json={"amount_minor": amount_minor, "allocated_on": allocated_on, "note": note},
        headers=headers,
    )
    assert response.status_code == 201, response.json()
    return dict(response.json())


def read_goal(client: TestClient, headers: dict[str, str], goal_id: str) -> dict:
    """Re-read one goal whatever its status — there is no single-goal endpoint."""
    for status in ("active", "reached", "archived"):
        for goal in list_goals(client, headers, status=status):
            if goal["id"] == goal_id:
                return goal
    raise AssertionError(f"goal {goal_id} not found in any status")


# --- creation -------------------------------------------------------------------------------


def test_a_new_goal_starts_active_and_empty(client: TestClient) -> None:
    headers = register(client)

    goal = create_goal(client, headers, target_date="2028-06-01")

    assert goal["name"] == "Fonds d'urgence"
    assert goal["target_minor"] == 1_000_000
    assert goal["target_date"] == "2028-06-01"
    assert goal["status"] == "active"
    assert goal["progress_minor"] == 0
    assert goal["progress_pct"] == 0.0


def test_a_target_must_be_positive(client: TestClient) -> None:
    headers = register(client)

    for target in (0, -1):
        response = client.post(
            "/api/v1/goals", json={**GOAL_PAYLOAD, "target_minor": target}, headers=headers
        )
        assert response.status_code == 422, target


def test_a_name_is_trimmed_and_may_not_be_blank(client: TestClient) -> None:
    headers = register(client)
    goal = create_goal(client, headers, name="  Voyage Japon  ")
    assert goal["name"] == "Voyage Japon"

    created = client.post("/api/v1/goals", json={**GOAL_PAYLOAD, "name": "   "}, headers=headers)
    patched = client.patch(f"/api/v1/goals/{goal['id']}", json={"name": " "}, headers=headers)

    assert created.status_code == 422
    assert patched.status_code == 422
    assert read_goal(client, headers, goal["id"])["name"] == "Voyage Japon"


# --- listing and patching -------------------------------------------------------------------


def test_listing_returns_the_users_goals_oldest_first(client: TestClient) -> None:
    headers = register(client)
    create_goal(client, headers, name="Fonds d'urgence")
    create_goal(client, headers, name="Voyage Japon")

    assert [goal["name"] for goal in list_goals(client, headers)] == [
        "Fonds d'urgence",
        "Voyage Japon",
    ]


def test_patching_edits_the_goal(client: TestClient) -> None:
    headers = register(client)
    goal = create_goal(client, headers)

    response = client.patch(
        f"/api/v1/goals/{goal['id']}",
        json={"name": "Nouvelle cuisine", "target_minor": 800_000},
        headers=headers,
    )

    assert response.status_code == 200, response.json()
    patched = response.json()
    assert patched["name"] == "Nouvelle cuisine"
    assert patched["target_minor"] == 800_000


def test_patching_a_null_deadline_removes_it_and_omitting_it_keeps_it(
    client: TestClient,
) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_date="2028-06-01")["id"]

    client.patch(f"/api/v1/goals/{goal_id}", json={"name": "Voyage"}, headers=headers)
    assert read_goal(client, headers, goal_id)["target_date"] == "2028-06-01"

    response = client.patch(f"/api/v1/goals/{goal_id}", json={"target_date": None}, headers=headers)
    assert response.status_code == 200, response.json()
    assert read_goal(client, headers, goal_id)["target_date"] is None


def test_patching_refuses_an_account_and_a_non_positive_target(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers)["id"]

    for payload in ({"account_id": "some-account"}, {"target_minor": 0}):
        response = client.patch(f"/api/v1/goals/{goal_id}", json=payload, headers=headers)
        assert response.status_code == 422, payload


def test_a_target_past_the_money_cap_is_refused(client: TestClient) -> None:
    """A huge amount is a 422, not a 500 from SQLite's 64-bit integers."""
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=10**15)["id"]

    for target in (10**15 + 1, 2**63):
        created = client.post(
            "/api/v1/goals", json={**GOAL_PAYLOAD, "target_minor": target}, headers=headers
        )
        patched = client.patch(
            f"/api/v1/goals/{goal_id}", json={"target_minor": target}, headers=headers
        )
        assert (created.status_code, patched.status_code) == (422, 422), target


# --- archiving ------------------------------------------------------------------------------


def test_archiving_hides_the_goal_from_the_grid(client: TestClient) -> None:
    headers = register(client)
    kept = create_goal(client, headers, name="Voyage Japon")
    archived = create_goal(client, headers, name="Nouvelle cuisine")

    archive_goal(client, headers, archived["id"])

    assert [goal["id"] for goal in list_goals(client, headers)] == [kept["id"]]
    assert [goal["id"] for goal in list_goals(client, headers, status="archived")] == [
        archived["id"]
    ]


def test_an_archived_goal_can_be_restored(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers)["id"]
    archive_goal(client, headers, goal_id)

    response = client.patch(f"/api/v1/goals/{goal_id}", json={"status": "active"}, headers=headers)

    assert response.status_code == 200, response.json()
    assert response.json()["status"] == "active"
    assert [goal["id"] for goal in list_goals(client, headers)] == [goal_id]


def test_a_client_may_not_claim_reached(client: TestClient) -> None:
    """`reached` is arithmetic over the ledger, not something a payload asserts."""
    headers = register(client)
    goal_id = create_goal(client, headers)["id"]

    response = client.patch(f"/api/v1/goals/{goal_id}", json={"status": "reached"}, headers=headers)

    assert response.status_code == 422


# --- deleting ------------------------------------------------------------------------------


def test_deleting_removes_the_goal_and_its_allocations(client: TestClient) -> None:
    headers = register(client)
    kept = create_goal(client, headers, name="Voyage Japon")
    deleted = create_goal(client, headers, name="Nouvelle cuisine")
    allocate(client, headers, deleted["id"], 30_000, note="Virement mensuel")
    allocate(client, headers, kept["id"], 12_000)

    response = client.delete(f"/api/v1/goals/{deleted['id']}", headers=headers)

    assert response.status_code == 204
    assert [goal["id"] for goal in list_goals(client, headers)] == [kept["id"]]
    assert list_goals(client, headers, status="archived") == []
    gone = client.get(f"/api/v1/goals/{deleted['id']}/allocations", headers=headers)
    assert gone.status_code == 404
    assert gone.json()["error"]["code"] == "GOAL_NOT_FOUND"
    assert read_goal(client, headers, kept["id"])["progress_minor"] == 12_000


# --- user scoping ---------------------------------------------------------------------------


def test_another_users_goal_is_not_found(client: TestClient) -> None:
    owner = register(client)
    other = register(client, email="bruno@example.com")
    goal_id = create_goal(client, owner)["id"]

    for method, url in (
        ("patch", f"/api/v1/goals/{goal_id}"),
        ("delete", f"/api/v1/goals/{goal_id}"),
    ):
        response = client.request(method.upper(), url, json={"name": "Vol"}, headers=other)
        assert response.status_code == 404, url
        assert response.json()["error"]["code"] == "GOAL_NOT_FOUND"

    assert list_goals(client, other) == []


# --- reached ---------------------------------------------------------------------------------


def test_a_goal_reaches_at_exactly_its_target(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]

    allocate(client, headers, goal_id, 399_999)
    assert read_goal(client, headers, goal_id)["status"] == "active"

    allocate(client, headers, goal_id, 1)
    reached = read_goal(client, headers, goal_id)
    assert reached["status"] == "reached"
    assert reached["progress_pct"] == 1.0


def test_a_reached_goal_is_not_auto_archived(client: TestClient) -> None:
    """Reaching a goal is the moment the panel is built around, so it stays on the grid."""
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    allocate(client, headers, goal_id, 400_000)

    assert [goal["id"] for goal in list_goals(client, headers)] == [goal_id]
    assert list_goals(client, headers, status="archived") == []


def test_raising_the_target_takes_a_goal_back_out_of_reached(client: TestClient) -> None:
    """`reached` is arithmetic over the current target, so moving the target re-runs it."""
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    allocate(client, headers, goal_id, 400_000)
    assert read_goal(client, headers, goal_id)["status"] == "reached"

    response = client.patch(
        f"/api/v1/goals/{goal_id}", json={"target_minor": 800_000}, headers=headers
    )

    assert response.status_code == 200, response.json()
    assert response.json()["status"] == "active"
    assert response.json()["progress_minor"] == 400_000


def test_lowering_the_target_under_the_progress_reports_reached(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=800_000)["id"]
    allocate(client, headers, goal_id, 400_000)

    response = client.patch(
        f"/api/v1/goals/{goal_id}", json={"target_minor": 400_000}, headers=headers
    )

    assert response.status_code == 200, response.json()
    assert response.json()["status"] == "reached"


def test_editing_an_archived_goal_leaves_it_archived(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    allocate(client, headers, goal_id, 400_000)
    archive_goal(client, headers, goal_id)

    response = client.patch(
        f"/api/v1/goals/{goal_id}", json={"target_minor": 200_000}, headers=headers
    )

    assert response.status_code == 200, response.json()
    assert response.json()["status"] == "archived"


def test_an_archived_goal_keeps_its_status_while_its_ledger_moves(client: TestClient) -> None:
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    archive_goal(client, headers, goal_id)

    allocate(client, headers, goal_id, 400_000)

    assert read_goal(client, headers, goal_id)["status"] == "archived"


def test_restoring_recomputes_reached_from_the_allocations(client: TestClient) -> None:
    """The status a goal carried when archived is not trusted: the target may have moved
    since, and reaching one target says nothing about reaching another."""
    headers = register(client)
    goal_id = create_goal(client, headers, target_minor=400_000)["id"]
    allocate(client, headers, goal_id, 400_000)
    archive_goal(client, headers, goal_id)

    client.patch(f"/api/v1/goals/{goal_id}", json={"target_minor": 800_000}, headers=headers)
    restored = client.patch(
        f"/api/v1/goals/{goal_id}", json={"status": "active"}, headers=headers
    ).json()

    assert restored["status"] == "active"
    assert restored["progress_minor"] == 400_000
