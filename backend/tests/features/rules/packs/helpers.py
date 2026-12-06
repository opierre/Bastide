"""Shared builders for the rule pack tests."""

from typing import Any, cast

from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.core.runs import get_run_launcher
from tests.runs import RunLauncherSpy

GROCERIES = "category.food.groceries"
TRANSIT = "category.transport.public_transit"
SALARY = "category.income.salary"


def entry(
    pattern: str,
    category_key: str = GROCERIES,
    *,
    field: str = "description_clean",
    type_: str = "contains",
    **extra: Any,
) -> dict[str, Any]:
    """One pack rule; `type_` avoids shadowing the builtin at the call sites."""
    return {
        "field": field,
        "type": type_,
        "pattern": pattern,
        "category_key": category_key,
        **extra,
    }


def pack(*entries: dict[str, Any], **overrides: Any) -> dict[str, Any]:
    """A minimal valid pack wrapping ``entries``."""
    return {
        "format_version": 1,
        "name": "Test pack",
        "locale": "fr",
        "rules": list(entries),
        **overrides,
    }


def preview(client: TestClient, headers: dict[str, str], **body: Any) -> tuple[int, dict]:
    response = client.post("/api/v1/rules/packs/preview", json=body, headers=headers)
    return response.status_code, response.json()


def import_pack(client: TestClient, headers: dict[str, str], **body: Any) -> tuple[int, dict]:
    """Import through a background run, driven to its end: the run's result, or the refusal.

    A finished run answers 200 with its result; a refused start answers with its own status.
    """
    overrides = cast(FastAPI, client.app).dependency_overrides
    spy = overrides.get(get_run_launcher)
    own_spy = spy is None
    if own_spy:
        launcher = RunLauncherSpy()
        overrides[get_run_launcher] = lambda: launcher
    else:
        launcher = cast(RunLauncherSpy, spy())
    try:
        started = client.post("/api/v1/rules/packs/import-runs", json=body, headers=headers)
        if started.status_code != 202:
            return started.status_code, started.json()
        launcher.drain()
    finally:
        if own_spy:
            del overrides[get_run_launcher]
    run_url = f"/api/v1/rules/packs/import-runs/{started.json()['id']}"
    run = client.get(run_url, headers=headers).json()
    assert run["status"] == "finished", run
    return 200, run["result"]


def export_pack(client: TestClient, headers: dict[str, str], **params: Any) -> dict:
    response = client.get("/api/v1/rules/packs/export", params=params, headers=headers)
    assert response.status_code == 200, response.text
    return response.json()


def category_id_for_key(client: TestClient, headers: dict[str, str], key: str) -> str:
    """The seeded system category carrying ``key`` — system rows store the i18n key in `name`."""
    categories = client.get("/api/v1/categories", headers=headers).json()
    match = [category for category in categories if category["name"] == key]
    assert match, f"{key} is not in the seeded catalog"
    return match[0]["id"]
