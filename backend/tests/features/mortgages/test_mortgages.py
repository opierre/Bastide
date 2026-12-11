"""Tests for the mortgages surface: CRUD, validation, archiving, derived figures, user scoping.

What is at stake is that a loan stays *declared*: every figure is the engine's, computed per
request, and nothing but the mortgage row itself is ever written.
"""

from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.features.properties.models import Property
from tests.api import register
from tests.db import open_session

TODAY = date(2026, 5, 15)

pytestmark = pytest.mark.today(TODAY)

LOAN_PAYLOAD = {
    "label": "Appartement Lyon 3e",
    "lender": "BNP Paribas",
    "kind": "mortgage",
    "repayment_type": "constant_payment",
    "principal_minor": 24_000_000,
    "annual_rate_bps": 345,
    "insurance_monthly_minor": 2_880,
    "term_months": 300,
    "first_payment_date": "2023-09-01",
    "upfront_fees_minor": 145_000,
}


def create_loan(client: TestClient, headers: dict[str, str], **overrides: object) -> dict:
    response = client.post("/api/v1/mortgages", json={**LOAN_PAYLOAD, **overrides}, headers=headers)
    assert response.status_code == 201, response.json()
    return dict(response.json())


def list_loans(client: TestClient, headers: dict[str, str], **params: str) -> list[dict]:
    response = client.get("/api/v1/mortgages", params=params, headers=headers)
    assert response.status_code == 200, response.json()
    return list(response.json())


def user_id_of(client: TestClient, headers: dict[str, str]) -> str:
    return str(client.get("/api/v1/auth/me", headers=headers).json()["user"]["id"])


def insert_property(tmp_path: Path, user_id: str) -> str:
    """Insert a property straight into the client's database (its API is another card)."""
    with open_session(tmp_path / "test.db") as session:
        prop = Property(
            user_id=user_id,
            label="Appartement Lyon 3e",
            kind="primary_residence",
            market_value_minor=31_000_000,
            valued_on=date(2026, 1, 1),
        )
        session.add(prop)
        session.commit()
        property_id = prop.id
    return property_id


# --- creation and derived figures -----------------------------------------------------------


def test_a_declared_loan_reports_the_engines_figures(client: TestClient) -> None:
    headers = register(client)

    loan = create_loan(client, headers)

    # 240 000,00 € at 3,45 % over 300 months, worked outside the engine: payment
    # 240 000 × r / (1 − (1 + r)⁻³⁰⁰) with r = 0,0345 / 12 → 1 195,07 €; 33 instalments paid by
    # TODAY; TAEG is the IRR of 238 550,00 € advanced against 1 223,87 € a month, annualised.
    assert loan["status"] == "active"
    assert loan["monthly_payment_minor"] == 119_507
    assert loan["total_instalment_minor"] == 122_387
    assert loan["outstanding_principal_minor"] == 22_254_271
    assert loan["paid_principal_pct"] == 727
    assert loan["remaining_months"] == 267
    assert loan["next_payment_on"] == "2026-06-01"
    assert loan["total_interest_minor"] == 11_852_118
    assert loan["total_insurance_minor"] == 864_000
    assert loan["total_cost_minor"] == 12_861_118
    assert loan["taeg_bps"] == 379
    assert loan["last_payment_on"] == "2048-08-01"


@pytest.mark.parametrize(
    ("overrides", "expected_bps"),
    [
        # The hand table loan: 850,00 € advanced against 261,28 € × 3 + 261,29 €, monthly IRR
        # ≈ 0,0881125, (1 + m)¹² − 1 ≈ 175,477 %. A proportional m × 12 would read 10 573.
        (
            {
                "principal_minor": 100_000,
                "annual_rate_bps": 1200,
                "term_months": 4,
                "insurance_monthly_minor": 500,
                "upfront_fees_minor": 15_000,
                "first_payment_date": "2026-01-31",
            },
            17_548,
        ),
        # No interest, insurance or fees: the loan costs nothing.
        (
            {
                "principal_minor": 1_000_000,
                "annual_rate_bps": 0,
                "term_months": 7,
                "insurance_monthly_minor": 0,
                "upfront_fees_minor": 0,
            },
            0,
        ),
    ],
)
def test_the_taeg_matches_a_hand_computed_rate(
    client: TestClient, overrides: dict[str, object], expected_bps: int
) -> None:
    headers = register(client)
    created = create_loan(client, headers, **overrides)

    response = client.get(f"/api/v1/mortgages/{created['id']}", headers=headers)

    assert response.status_code == 200, response.json()
    assert response.json()["taeg_bps"] == expected_bps


def test_a_future_dated_loan_owes_its_whole_principal(client: TestClient) -> None:
    headers = register(client)

    loan = create_loan(client, headers, first_payment_date="2027-01-10")

    assert loan["outstanding_principal_minor"] == 24_000_000
    assert loan["paid_principal_pct"] == 0
    assert loan["remaining_months"] == 300
    assert loan["next_payment_on"] == "2027-01-10"


def test_a_run_out_loan_is_not_auto_repaid(client: TestClient) -> None:
    """Status is user intent: a finished schedule reads 0 months left and stays active."""
    headers = register(client)

    loan = create_loan(client, headers, first_payment_date="2020-01-01", term_months=24)

    assert loan["status"] == "active"
    assert loan["remaining_months"] == 0
    assert loan["outstanding_principal_minor"] == 0
    assert loan["paid_principal_pct"] == 10_000
    assert loan["next_payment_on"] is None
    assert list_loans(client, headers, status="repaid") == []


# --- validation ------------------------------------------------------------------------------


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("principal_minor", 0),
        ("principal_minor", -1),
        ("term_months", 0),
        ("term_months", -12),
        ("annual_rate_bps", -1),
        ("insurance_monthly_minor", -1),
        ("upfront_fees_minor", -1),
        ("repayment_type", "stepped"),
        ("kind", "student"),
        ("label", ""),
        ("first_payment_date", "not-a-date"),
        ("principal_minor", 2**31),
        ("principal_minor", 2**63),
        ("term_months", 601),
        ("annual_rate_bps", 10_001),
        ("insurance_monthly_minor", 2**31),
        ("upfront_fees_minor", 2**31),
        ("first_payment_date", "1899-12-31"),
        ("first_payment_date", "9999-01-01"),
    ],
)
def test_the_validation_matrix(client: TestClient, field: str, value: object) -> None:
    headers = register(client)

    response = client.post(
        "/api/v1/mortgages", json={**LOAN_PAYLOAD, field: value}, headers=headers
    )

    assert response.status_code == 422, (field, value)


def test_a_loan_at_every_upper_bound_is_accepted(client: TestClient) -> None:
    headers = register(client)

    loan = create_loan(
        client,
        headers,
        repayment_type="interest_only",
        principal_minor=2**31 - 1,
        annual_rate_bps=10_000,
        insurance_monthly_minor=2**31 - 1,
        term_months=600,
        first_payment_date="2100-12-31",
    )

    assert loan["term_months"] == 600


def test_a_zero_rate_loan_is_accepted(client: TestClient) -> None:
    headers = register(client)

    loan = create_loan(client, headers, annual_rate_bps=0, principal_minor=1_200_000)

    assert loan["monthly_payment_minor"] == 4_000
    assert loan["total_interest_minor"] == 0


def test_a_degenerate_loan_is_refused_in_the_error_envelope(client: TestClient) -> None:
    """An instalment rounding to less than its own interest has no schedule to draw."""
    headers = register(client)

    response = client.post(
        "/api/v1/mortgages",
        json={**LOAN_PAYLOAD, "principal_minor": 100, "upfront_fees_minor": 0},
        headers=headers,
    )

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "MORTGAGE_NON_AMORTIZING"
    assert list_loans(client, headers) == []


def test_fees_swallowing_the_principal_are_refused(client: TestClient) -> None:
    headers = register(client)

    response = client.post(
        "/api/v1/mortgages",
        json={**LOAN_PAYLOAD, "principal_minor": 145_000, "upfront_fees_minor": 145_000},
        headers=headers,
    )

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "MORTGAGE_FEES_EXCEED_PRINCIPAL"


def test_a_degenerate_patch_leaves_the_loan_untouched(client: TestClient) -> None:
    headers = register(client)
    loan = create_loan(client, headers)

    response = client.patch(
        f"/api/v1/mortgages/{loan['id']}",
        json={"principal_minor": 100, "upfront_fees_minor": 0, "label": "Renamed"},
        headers=headers,
    )

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "MORTGAGE_NON_AMORTIZING"
    assert client.get(f"/api/v1/mortgages/{loan['id']}", headers=headers).json() == loan


def test_patching_refuses_invalid_values(client: TestClient) -> None:
    headers = register(client)
    loan_id = create_loan(client, headers)["id"]

    for payload in (
        {"principal_minor": 0},
        {"term_months": 0},
        {"annual_rate_bps": -1},
        {"kind": "student"},
        {"status": "paused"},
        {"currency": "USD"},
    ):
        response = client.patch(f"/api/v1/mortgages/{loan_id}", json=payload, headers=headers)
        assert response.status_code == 422, payload


# --- properties -------------------------------------------------------------------------------


def test_a_loan_links_to_the_users_own_property(client: TestClient, tmp_path: Path) -> None:
    headers = register(client)
    property_id = insert_property(tmp_path, user_id_of(client, headers))

    assert create_loan(client, headers, property_id=property_id)["property_id"] == property_id


def test_another_users_property_is_refused(client: TestClient, tmp_path: Path) -> None:
    owner = register(client)
    other = register(client, email="bruno@example.com")
    property_id = insert_property(tmp_path, user_id_of(client, owner))
    loan_id = create_loan(client, other)["id"]

    created = client.post(
        "/api/v1/mortgages", json={**LOAN_PAYLOAD, "property_id": property_id}, headers=other
    )
    patched = client.patch(
        f"/api/v1/mortgages/{loan_id}", json={"property_id": property_id}, headers=other
    )
    missing = client.post(
        "/api/v1/mortgages", json={**LOAN_PAYLOAD, "property_id": "no-such-id"}, headers=other
    )

    for response in (created, patched, missing):
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "MORTGAGE_PROPERTY_INVALID"


# --- patching and status ---------------------------------------------------------------------


def test_patching_recomputes_the_derived_figures(client: TestClient) -> None:
    headers = register(client)
    loan = create_loan(client, headers)

    response = client.patch(
        f"/api/v1/mortgages/{loan['id']}",
        json={"annual_rate_bps": 200, "lender": "LCL"},
        headers=headers,
    )

    assert response.status_code == 200, response.json()
    patched = response.json()
    assert patched["lender"] == "LCL"
    assert patched["annual_rate_bps"] == 200
    assert patched["monthly_payment_minor"] < loan["monthly_payment_minor"]
    assert patched["total_interest_minor"] < loan["total_interest_minor"]


def test_repaid_is_reached_only_by_patch(client: TestClient) -> None:
    headers = register(client)
    loan_id = create_loan(client, headers)["id"]

    response = client.patch(
        f"/api/v1/mortgages/{loan_id}", json={"status": "repaid"}, headers=headers
    )

    assert response.status_code == 200, response.json()
    assert response.json()["status"] == "repaid"
    assert [loan["id"] for loan in list_loans(client, headers)] == [loan_id]
    assert [loan["id"] for loan in list_loans(client, headers, status="repaid")] == [loan_id]


def test_deleting_archives_and_hides_the_loan(client: TestClient) -> None:
    headers = register(client)
    kept = create_loan(client, headers, label="Appartement")
    archived = create_loan(client, headers, label="Travaux")

    response = client.delete(f"/api/v1/mortgages/{archived['id']}", headers=headers)

    assert response.status_code == 204
    assert [loan["id"] for loan in list_loans(client, headers)] == [kept["id"]]
    assert [loan["id"] for loan in list_loans(client, headers, status="archived")] == [
        archived["id"]
    ]
    detail = client.get(f"/api/v1/mortgages/{archived['id']}", headers=headers)
    assert detail.json()["status"] == "archived"


def test_an_archived_loan_can_be_restored(client: TestClient) -> None:
    headers = register(client)
    loan_id = create_loan(client, headers)["id"]
    client.delete(f"/api/v1/mortgages/{loan_id}", headers=headers)

    response = client.patch(
        f"/api/v1/mortgages/{loan_id}", json={"status": "active"}, headers=headers
    )

    assert response.status_code == 200, response.json()
    assert response.json()["status"] == "active"
    assert [loan["id"] for loan in list_loans(client, headers)] == [loan_id]


# --- user scoping ----------------------------------------------------------------------------


def test_another_users_loan_is_not_found(client: TestClient) -> None:
    owner = register(client)
    other = register(client, email="bruno@example.com")
    loan_id = create_loan(client, owner)["id"]

    for method, url in (
        ("GET", f"/api/v1/mortgages/{loan_id}"),
        ("PATCH", f"/api/v1/mortgages/{loan_id}"),
        ("DELETE", f"/api/v1/mortgages/{loan_id}"),
    ):
        response = client.request(method, url, json={"label": "Vol"}, headers=other)
        assert response.status_code == 404, url
        assert response.json()["error"]["code"] == "MORTGAGE_NOT_FOUND"

    assert list_loans(client, other) == []
    assert (
        client.get(f"/api/v1/mortgages/{loan_id}", headers=owner).json()["label"]
        == (LOAN_PAYLOAD["label"])
    )
