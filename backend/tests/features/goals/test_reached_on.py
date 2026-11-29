"""Tests for the date a goal was reached: derived from its ledger, never stored."""

from fastapi.testclient import TestClient

from tests.api import register
from tests.features.goals.test_goals import allocate, create_goal, list_goals


def test_the_api_reports_the_reached_date(client: TestClient) -> None:
    headers = register(client)
    goal = create_goal(client, headers, target_minor=100_000)
    other = create_goal(client, headers, name="Voyage", target_minor=500_000)
    allocate(client, headers, goal["id"], 60_000, allocated_on="2026-02-01")
    allocate(client, headers, goal["id"], 40_000, allocated_on="2026-04-12")
    allocate(client, headers, other["id"], 10_000, allocated_on="2026-04-12")

    listed = {row["id"]: row for row in list_goals(client, headers)}

    assert listed[goal["id"]]["status"] == "reached"
    assert listed[goal["id"]]["reached_on"] == "2026-04-12"
    assert listed[other["id"]]["reached_on"] is None
