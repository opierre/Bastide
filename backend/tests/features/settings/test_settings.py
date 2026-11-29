"""User settings: defaults on first read, partial patches, validation, the data location."""

from pathlib import Path

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.core.config import Settings, get_settings
from tests.api import register

DEFAULTS = {
    "ai_enabled": False,
    "inference_base_url": "http://127.0.0.1:11434/v1",
    "model_tag": None,
    "confidence_threshold": 0.80,
    "last_backup_at": None,
    "declared_monthly_income_minor": None,
    "update_check_enabled": False,
    "savings_rate_goal_percent": 20,
}


def test_settings_start_at_defaults_and_a_patch_changes_only_what_it_carries(
    client: TestClient,
) -> None:
    amelie = register(client, "amelie@example.com")
    bruno = register(client, "bruno@example.com")
    assert client.get("/api/v1/settings", headers=amelie).json() == DEFAULTS

    client.patch(
        "/api/v1/settings",
        json={"ai_enabled": True, "model_tag": "gemma4:e4b", "confidence_threshold": 0.6},
        headers=amelie,
    )
    response = client.patch(
        "/api/v1/settings",
        json={"confidence_threshold": 0.9, "inference_base_url": "http://[::1]:11434/v1"},
        headers=amelie,
    )

    assert response.status_code == 200
    assert response.json() == {
        **DEFAULTS,
        "ai_enabled": True,
        "model_tag": "gemma4:e4b",
        "confidence_threshold": 0.9,
        "inference_base_url": "http://[::1]:11434/v1",
    }
    assert client.get("/api/v1/settings", headers=amelie).json() == response.json()
    assert client.get("/api/v1/settings", headers=bruno).json() == DEFAULTS


@pytest.mark.parametrize(
    "patch",
    [
        {"confidence_threshold": -0.1},
        {"confidence_threshold": 1.1},
        # The inference runtime must stay on this machine, over HTTP.
        {"inference_base_url": "https://api.openai.com/v1"},
        {"inference_base_url": "http://192.168.1.20:11434/v1"},
        {"inference_base_url": "ftp://127.0.0.1/v1"},
        {"inference_base_url": "127.0.0.1:11434"},
        {"declared_monthly_income_minor": 0},
        {"savings_rate_goal_percent": 0},
        {"savings_rate_goal_percent": 51},
        {"savings_rate_goal_percent": 20.5},
    ],
)
def test_an_out_of_range_setting_is_refused(client: TestClient, patch: dict[str, object]) -> None:
    headers = register(client)

    assert client.patch("/api/v1/settings", json=patch, headers=headers).status_code == 422


def test_null_clears_the_declared_income_but_keeps_the_savings_goal(client: TestClient) -> None:
    headers = register(client)
    client.patch(
        "/api/v1/settings",
        json={"declared_monthly_income_minor": 460_000, "savings_rate_goal_percent": 35},
        headers=headers,
    )

    response = client.patch(
        "/api/v1/settings",
        json={"declared_monthly_income_minor": None, "savings_rate_goal_percent": None},
        headers=headers,
    )

    # A null income falls back to the ledger median; a null goal is not a goal.
    assert response.json()["declared_monthly_income_minor"] is None
    assert response.json()["savings_rate_goal_percent"] == 35


def test_data_location_reports_the_datastore_in_use(
    app: FastAPI, client: TestClient, tmp_path: Path
) -> None:
    # A backend started with `--data-dir` resolves a non-default path: report that one.
    custom = tmp_path / "custom-data" / "bastide.db"
    app.dependency_overrides[get_settings] = lambda: Settings(db_path=custom.as_posix())
    headers = register(client)

    response = client.get("/api/v1/settings/data-location", headers=headers)

    assert response.status_code == 200
    assert response.json() == {"db_path": custom.as_posix(), "data_dir": str(custom.parent)}
