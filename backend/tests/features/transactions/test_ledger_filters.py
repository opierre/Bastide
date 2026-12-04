"""Which rows a total counts: one test per named ledger filter.

The filters live in `app.features.transactions.ledger`. Each rule is checked once, here, through
the endpoints of the features that pick it, instead of again in every feature's tests. Where two
features pick different filters on purpose, the test shows both sides on the same rows.
"""

from datetime import date, timedelta
from pathlib import Path
from typing import cast

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from app.features.mortgages.router import get_today as mortgages_today
from app.features.networth.router import get_today as networth_today
from tests.api import register
from tests.factories import create_account, create_category, insert_transaction

TODAY = date(2026, 5, 15)

#: The month the dashboard is read for, and a day inside it.
MONTH = "2026-04"
DAY = date(2026, 4, 10)

#: Three complete months before TODAY: the least the debt ratio reads a ledger income from.
INCOME_MONTHS = (date(2026, 2, 5), date(2026, 3, 5), date(2026, 4, 5))


@pytest.fixture(autouse=True)
def pinned_today(client: TestClient) -> None:
    overrides = cast(FastAPI, client.app).dependency_overrides
    overrides[mortgages_today] = lambda: TODAY
    overrides[networth_today] = lambda: TODAY


def _system_category(client: TestClient, headers: dict[str, str], key: str) -> str:
    response = client.get("/api/v1/categories", headers=headers)
    return next(row["id"] for row in response.json() if row["name"] == key)


def _book_monthly(
    tmp_path: Path, account_id: str, amount_minor: int, category_id: str | None
) -> None:
    for day in INCOME_MONTHS:
        insert_transaction(
            tmp_path,
            account_id,
            booked_date=day,
            amount_minor=amount_minor,
            category_id=category_id,
        )


def _dashboard(client: TestClient, headers: dict[str, str]) -> dict:
    response = client.get("/api/v1/dashboard/month", params={"month": MONTH}, headers=headers)
    assert response.status_code == 200, response.json()
    return dict(response.json())


def _habits(client: TestClient, headers: dict[str, str]) -> dict:
    response = client.get("/api/v1/dashboard/habits", params={"month": MONTH}, headers=headers)
    assert response.status_code == 200, response.json()
    return dict(response.json())


def _debt_ratio_income(client: TestClient, headers: dict[str, str]) -> int | None:
    response = client.get("/api/v1/mortgages/summary", headers=headers)
    assert response.status_code == 200, response.json()
    return response.json()["monthly_income_minor"]


def _net_worth(client: TestClient, headers: dict[str, str]) -> dict:
    response = client.get("/api/v1/networth/summary", headers=headers)
    assert response.status_code == 200, response.json()
    return dict(response.json())


def test_a_transfer_counts_in_no_dashboard_flow(client: TestClient, tmp_path: Path) -> None:
    # NOT_A_TRANSFER: money moved to savings and back is neither earned nor spent.
    headers = register(client)
    account_id = create_account(client, headers)
    groceries = create_category(client, headers)
    savings = _system_category(client, headers, "category.finance.savings")
    insert_transaction(
        tmp_path, account_id, booked_date=DAY, amount_minor=-50_000, category_id=savings
    )
    insert_transaction(
        tmp_path, account_id, booked_date=DAY, amount_minor=20_000, category_id=savings
    )
    insert_transaction(
        tmp_path, account_id, booked_date=DAY, amount_minor=-2_000, category_id=groceries
    )

    month = _dashboard(client, headers)
    habits = _habits(client, headers)

    assert (month["summary"]["income_minor"], month["summary"]["expense_minor"]) == (0, 2_000)
    assert [row["category_id"] for row in month["summary"]["by_category"]] == [groceries]
    assert month["savings"]["series"][-1]["saved_minor"] == -2_000
    assert [row["category_id"] for row in habits["rows"]] == [groceries]


def test_income_by_sign_counts_uncategorized_rows_and_income_by_category_does_not(
    client: TestClient, tmp_path: Path
) -> None:
    # The dashboard reads INCOME_BY_SIGN; the debt ratio reads INCOME_BY_CATEGORY, so an
    # uncategorized inflow (a refund, a gift) does not lift what the user is said to earn.
    headers = register(client)
    account_id = create_account(client, headers)
    salary = create_category(client, headers, kind="income", name="Salaire")
    _book_monthly(tmp_path, account_id, 300_000, salary)
    _book_monthly(tmp_path, account_id, 50_000, None)
    insert_transaction(tmp_path, account_id, booked_date=DAY, amount_minor=-3_000)

    summary = _dashboard(client, headers)["summary"]

    assert (summary["income_minor"], summary["expense_minor"]) == (350_000, 3_000)
    assert _debt_ratio_income(client, headers) == 300_000


def test_archived_accounts_count_on_the_dashboard_only(client: TestClient, tmp_path: Path) -> None:
    # The dashboard reads ANY_ACCOUNT: what an archived account earned still happened in its
    # month. The debt ratio reads ACTIVE_ACCOUNT and net worth COUNTS_TOWARD_NET_WORTH.
    headers = register(client)
    live = create_account(client, headers)
    archived = create_account(
        client, headers, name="Livret", type="savings", opening_balance_minor=900_000
    )
    salary = create_category(client, headers, kind="income", name="Salaire")
    _book_monthly(tmp_path, live, 300_000, salary)
    _book_monthly(tmp_path, archived, 100_000, salary)
    assert client.delete(f"/api/v1/accounts/{archived}", headers=headers).status_code == 204

    net_worth = _net_worth(client, headers)

    assert _dashboard(client, headers)["summary"]["income_minor"] == 400_000
    assert _debt_ratio_income(client, headers) == 300_000
    assert net_worth["assets"]["accounts_minor"] == 100_000
    assert [entry["key"] for entry in net_worth["composition"]] == ["checking"]


def test_a_deferred_card_is_left_out_of_net_worth(client: TestClient) -> None:
    # COUNTS_TOWARD_NET_WORTH: what the card owes is settled by the account it is paid from,
    # which already counts.
    headers = register(client)
    checking = create_account(client, headers)
    create_account(
        client,
        headers,
        name="Carte",
        type="deferred_card",
        opening_balance_minor=-32_040,
        settlement_account_id=checking,
    )

    net_worth = _net_worth(client, headers)

    assert net_worth["assets"]["accounts_minor"] == 100_000
    assert [entry["key"] for entry in net_worth["composition"]] == ["checking"]


def test_a_card_settlement_is_no_subscription_but_a_savings_transfer_recurs(
    client: TestClient, tmp_path: Path
) -> None:
    # Recurring detection leaves out `is_card_settlement` rows only, by category key: a
    # monthly savings transfer, of the same transfer kind, is still a recurring series.
    headers = register(client)
    account_id = create_account(client, headers)
    settlement = _system_category(client, headers, "category.finance.card_settlement")
    savings = _system_category(client, headers, "category.finance.savings")
    for offset in (0, 30, 60):
        day = date(2026, 1, 15) + timedelta(days=offset)
        for label, amount, category_id in (
            ("PRLV MENSUEL VISA PREMIER", -64_210, settlement),
            ("VIR PERMANENT LIVRET A", -20_000, savings),
        ):
            insert_transaction(
                tmp_path,
                account_id,
                booked_date=day,
                amount_minor=amount,
                description_clean=f"{label} REF {offset}0114887",
                category_id=category_id,
            )

    detected = client.post("/api/v1/recurring/detect", json={}, headers=headers)
    listed = client.get("/api/v1/recurring", headers=headers).json()

    assert detected.json() == {"created_count": 1, "updated_count": 0}
    assert [series["expected_amount_minor"] for series in listed] == [-20_000]


def test_a_card_settlement_is_never_offered_to_a_series(client: TestClient, tmp_path: Path) -> None:
    # Adding to a series applies the same `is_card_settlement` rule as detection: the settlement
    # is not offered, an uncategorized outflow and a savings transfer are.
    headers = register(client)
    account_id = create_account(client, headers)
    settlement = _system_category(client, headers, "category.finance.card_settlement")
    savings = _system_category(client, headers, "category.finance.savings")
    rows = {}
    for label, amount, category_id in (
        ("PRLV MENSUEL VISA PREMIER", -64_210, settlement),
        ("VIR PERMANENT LIVRET A", -20_000, savings),
        ("CB BOULANGERIE DU PORT", -450, None),
    ):
        rows[label] = insert_transaction(
            tmp_path,
            account_id,
            booked_date=DAY,
            amount_minor=amount,
            description_clean=label,
            category_id=category_id,
        )
    created = client.post(
        "/api/v1/recurring",
        json={
            "label": "Livret",
            "account_id": account_id,
            "cadence": "monthly",
            "expected_amount_minor": -20_000,
            "transaction_ids": [rows["VIR PERMANENT LIVRET A"]],
        },
        headers=headers,
    )
    assert created.status_code == 201, created.json()
    series_id = created.json()["id"]

    page = client.get(f"/api/v1/recurring/{series_id}/candidates", headers=headers).json()

    assert [item["id"] for item in page["items"]] == [rows["CB BOULANGERIE DU PORT"]]
