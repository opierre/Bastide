"""Tests for the account balance rule, read where it shows: the detail curve and net worth.

One rule: a balance at a month end is the nearest snapshot at or before it (or the opening
balance without one) plus the rows booked since. The account detail curve and the net-worth
series both draw it, and must agree month for month.
"""

from datetime import date
from pathlib import Path

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.features.accounts.models import AccountBalanceSnapshot
from app.features.accounts.router import today
from app.features.networth.router import get_today
from tests.api import register
from tests.db import open_session
from tests.features.recurring.factories import insert_transaction

TODAY = date(2026, 5, 15)

Rows = list[tuple[date, int]]


@pytest.fixture
def pinned(app: FastAPI, client: TestClient) -> TestClient:
    """The client, with the overview and net worth computed as of `TODAY`."""
    app.dependency_overrides[today] = lambda: TODAY
    app.dependency_overrides[get_today] = lambda: TODAY
    return client


def _account(client: TestClient, headers: dict[str, str], opening: int, type_: str) -> str:
    response = client.post(
        "/api/v1/accounts",
        json={
            "name": f"Compte {type_}",
            "type": type_,
            "institution": "Caisse Locale",
            "opening_balance_minor": opening,
        },
        headers=headers,
    )
    assert response.status_code == 201, response.json()
    return str(response.json()["id"])


def _seed(tmp_path: Path, account_id: str, snapshots: Rows, rows: Rows) -> None:
    """Rows and snapshots no endpoint writes as given: a snapshot may disagree with the rows."""
    for number, (booked, amount) in enumerate(rows):
        insert_transaction(
            tmp_path,
            account_id,
            booked_date=booked,
            amount_minor=amount,
            description=f"VIREMENT {number}",
        )
    session = open_session(tmp_path / "test.db")
    session.add_all(
        AccountBalanceSnapshot(account_id=account_id, period_end=period_end, balance_minor=balance)
        for period_end, balance in snapshots
    )
    session.commit()
    session.close()


def _curve(client: TestClient, headers: dict[str, str], account_id: str) -> Rows:
    response = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers)
    assert response.status_code == 200, response.json()
    return [
        (date.fromisoformat(point["as_of"]), point["balance_minor"])
        for point in response.json()["balance_history"]
    ]


def _net_worth(client: TestClient, headers: dict[str, str]) -> list[tuple[str, int]]:
    response = client.get("/api/v1/networth/summary", headers=headers)
    assert response.status_code == 200, response.json()
    return [(point["month"], point["net_worth_minor"]) for point in response.json()["series"]]


_ROWS = [(date(2026, 2, 10), 50_000), (date(2026, 3, 5), -20_000)]


@pytest.mark.parametrize(
    ("opening", "snapshots", "shifted_to", "curve", "net_worth"),
    [
        pytest.param(
            100_000,
            [],
            None,
            [150_000, 130_000, 130_000, 130_000],
            [],
            id="no snapshot: the opening balance plus the rows",
        ),
        pytest.param(
            100_000,
            [(date(2026, 1, 31), 300_000)],
            None,
            [350_000, 330_000, 330_000, 330_000],
            [("2026-01", 300_000)],
            id="a snapshot before the first row is the base",
        ),
        pytest.param(
            100_000,
            [(date(2026, 2, 28), 400_000)],
            None,
            [400_000, 380_000, 380_000, 380_000],
            [("2026-02", 400_000)],
            id="rows up to a snapshot are in it, rows after are added",
        ),
        pytest.param(
            100_000,
            [(date(2026, 2, 28), 150_000)],
            160_000,
            [210_000, 190_000, 190_000, 190_000],
            [("2026-02", 210_000)],
            id="a shifted opening balance moves every point",
        ),
    ],
)
def test_the_curve_and_net_worth_follow_one_balance_rule(
    pinned: TestClient,
    tmp_path: Path,
    opening: int,
    snapshots: Rows,
    shifted_to: int | None,
    curve: list[int],
    net_worth: list[tuple[str, int]],
) -> None:
    headers = register(pinned)
    account = _account(pinned, headers, opening, "checking")
    _seed(tmp_path, account, snapshots, _ROWS)
    if shifted_to is not None:
        response = pinned.patch(
            f"/api/v1/accounts/{account}",
            json={"opening_balance_minor": shifted_to},
            headers=headers,
        )
        assert response.status_code == 200, response.json()

    month_ends = [date(2026, 2, 28), date(2026, 3, 31), date(2026, 4, 30), TODAY]
    assert _curve(pinned, headers, account) == list(zip(month_ends, curve, strict=True))
    assert _net_worth(pinned, headers) == net_worth


def test_net_worth_adds_up_each_accounts_curve(pinned: TestClient, tmp_path: Path) -> None:
    """In a month one account has a snapshot for, the others count at their own balance."""
    headers = register(pinned)
    first = _account(pinned, headers, 0, "checking")
    second = _account(pinned, headers, 0, "savings")
    third = _account(pinned, headers, 30_000, "cash")
    _seed(tmp_path, first, [(date(2026, 3, 31), 1_050_000)], [(date(2026, 3, 2), 1_000)])
    _seed(tmp_path, second, [(date(2026, 2, 28), 1_200_000)], [(date(2026, 3, 12), -45_000)])
    _seed(tmp_path, third, [], [(date(2026, 3, 20), -2_500)])

    march = date(2026, 3, 31)
    balances = [dict(_curve(pinned, headers, account))[march] for account in (first, second, third)]

    assert balances == [1_050_000, 1_155_000, 27_500]
    assert dict(_net_worth(pinned, headers))["2026-03"] == sum(balances)
