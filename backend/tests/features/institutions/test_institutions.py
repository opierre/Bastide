"""Institutions: one entry per name in use, renamed and given a logo everywhere at once."""

import base64
import io
from typing import Any

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from tests.api import register
from tests.factories import create_account

_URL = "/api/v1/institutions"


def _picture(colour: tuple[int, int, int] = (0, 90, 90)) -> str:
    output = io.BytesIO()
    Image.new("RGB", (300, 200), colour).save(output, format="PNG")
    return base64.b64encode(output.getvalue()).decode()


def _placement(client: TestClient, headers: dict[str, str], institution: str) -> None:
    response = client.post(
        "/api/v1/investments",
        json={
            "name": "Plan",
            "institution": institution,
            "envelope": "pea",
            "opened_on": "2024-01-10",
        },
        headers=headers,
    )
    assert response.status_code == 201, response.json()


def _loan(client: TestClient, headers: dict[str, str], lender: str) -> None:
    response = client.post(
        "/api/v1/mortgages",
        json={
            "label": "Travaux",
            "lender": lender,
            "kind": "works",
            "repayment_type": "constant_payment",
            "principal_minor": 1_000_000,
            "annual_rate_bps": 300,
            "insurance_monthly_minor": 0,
            "term_months": 60,
            "first_payment_date": "2025-02-05",
        },
        headers=headers,
    )
    assert response.status_code == 201, response.json()


@pytest.fixture
def headers(client: TestClient) -> dict[str, str]:
    """A user whose account, placement and loan spell « Crédit Rivage » three ways."""
    headers = register(client)
    create_account(client, headers, institution="Crédit Rivage")
    _placement(client, headers, "credit  rivage")
    _loan(client, headers, "CRÉDIT RIVAGE")
    return headers


def _list(client: TestClient, headers: dict[str, str]) -> list[dict[str, Any]]:
    response = client.get(_URL, headers=headers)
    assert response.status_code == 200, response.json()
    return response.json()


def _edit(client: TestClient, headers: dict[str, str], **body: object) -> dict[str, Any]:
    """Edit the caller's institution called `institution`."""
    url = _url(client, headers, str(body.pop("institution")))
    response = client.patch(url, json=body, headers=headers)
    assert response.status_code == 200, response.json()
    return response.json()


def _url(client: TestClient, headers: dict[str, str], name: str) -> str:
    return f"{_URL}/{next(row['id'] for row in _list(client, headers) if row['name'] == name)}"


def _logo(client: TestClient, headers: dict[str, str], institution: dict[str, Any]):
    return client.get(f"{_URL}/{institution['id']}/logo", headers=headers)


def test_spellings_apart_by_case_accents_or_spaces_are_one_institution(
    client: TestClient, headers: dict[str, str]
) -> None:
    create_account(client, headers, institution="Caisse d’Exemple")
    create_account(client, headers, institution="Caisse d'exemple")
    create_account(client, headers, institution="Rivage")

    listed = _list(client, headers)

    assert [
        (row["name"], row["account_count"], row["placement_count"], row["loan_count"])
        for row in listed
    ] == [("Caisse d’Exemple", 2, 0, 0), ("Crédit Rivage", 1, 1, 1), ("Rivage", 1, 0, 0)]
    assert listed[1]["logo_updated_at"] is None
    # What points at it reads back the institution's own spelling.
    placements = client.get("/api/v1/investments", headers=headers).json()
    assert placements[0]["institution"] == "Crédit Rivage"


def test_an_institution_nothing_names_any_more_leaves_the_list(
    client: TestClient, headers: dict[str, str]
) -> None:
    placement = client.get("/api/v1/investments", headers=headers).json()[0]
    url = f"/api/v1/investments/{placement['id']}"

    moved = client.patch(url, json={"institution": "banque montclar"}, headers=headers)
    assert moved.json()["institution"] == "banque montclar"
    assert [row["name"] for row in _list(client, headers)] == ["banque montclar", "Crédit Rivage"]

    assert client.delete(url, headers=headers).status_code == 204
    assert [row["name"] for row in _list(client, headers)] == ["Crédit Rivage"]
    # Its name is free: taking it needs no merge.
    taken = _edit(client, headers, institution="Crédit Rivage", name="Banque Montclar")
    assert (taken["name"], taken["account_count"], taken["loan_count"]) == ("Banque Montclar", 1, 1)


def test_a_rename_reaches_every_account_placement_and_loan_and_keeps_the_logo(
    client: TestClient, headers: dict[str, str]
) -> None:
    before = _edit(
        client, headers, institution="Crédit Rivage", name="Crédit Rivage", logo=_picture()
    )

    renamed = _edit(client, headers, institution="Crédit Rivage", name=" Banque du Rivage ")

    assert renamed == before | {"name": "Banque du Rivage"}
    accounts = client.get("/api/v1/accounts", headers=headers).json()
    placements = client.get("/api/v1/investments", headers=headers).json()
    loans = client.get("/api/v1/mortgages", headers=headers).json()
    assert accounts[0]["institution"] == "Banque du Rivage"
    assert placements[0]["institution"] == "Banque du Rivage"
    assert loans[0]["lender"] == "Banque du Rivage"


def test_a_logo_is_served_as_a_png_until_replaced_or_removed(
    client: TestClient, headers: dict[str, str]
) -> None:
    first = _edit(
        client, headers, institution="Crédit Rivage", name="Crédit Rivage", logo=_picture()
    )
    served = _logo(client, headers, first)
    assert served.headers["content-type"] == "image/png"
    with Image.open(io.BytesIO(served.content)) as image:
        assert (image.format, image.size) == ("PNG", (256, 256))
    cached = {**headers, "If-None-Match": served.headers["etag"]}
    assert client.get(f"{_URL}/{first['id']}/logo", headers=cached).status_code == 304

    second = _edit(
        client,
        headers,
        institution="Crédit Rivage",
        name="Crédit Rivage",
        logo=_picture((200, 0, 0)),
    )
    assert _logo(client, headers, second).content != served.content

    removed = _edit(client, headers, institution="Crédit Rivage", name="Crédit Rivage", logo=None)
    assert removed["logo_updated_at"] is None
    assert _logo(client, headers, second).json()["error"]["code"] == "INSTITUTION_LOGO_NOT_FOUND"


@pytest.mark.parametrize("target_has_logo", [True, False])
def test_taking_another_institutions_name_merges_the_two_once_confirmed(
    client: TestClient, headers: dict[str, str], target_has_logo: bool
) -> None:
    create_account(client, headers, institution="Banque Montclar")
    source = _edit(
        client, headers, institution="Crédit Rivage", name="Crédit Rivage", logo=_picture()
    )
    expected = _logo(client, headers, source).content
    if target_has_logo:
        target = _edit(
            client,
            headers,
            institution="Banque Montclar",
            name="Banque Montclar",
            logo=_picture((200, 0, 0)),
        )
        expected = _logo(client, headers, target).content
    url = _url(client, headers, "Crédit Rivage")

    refused = client.patch(url, json={"name": "banque montclar"}, headers=headers)

    assert refused.status_code == 409
    assert refused.json()["error"]["code"] == "INSTITUTION_EXISTS"
    assert refused.json()["error"]["details"] == {
        "name": "Banque Montclar",
        "has_logo": target_has_logo,
    }
    assert len(_list(client, headers)) == 2

    merged = _edit(client, headers, institution="Crédit Rivage", name="banque montclar", merge=True)

    assert merged["name"] == "Banque Montclar"
    assert (merged["account_count"], merged["placement_count"], merged["loan_count"]) == (2, 1, 1)
    assert _logo(client, headers, merged).content == expected
    assert _list(client, headers) == [merged]


def test_a_refused_edit_changes_nothing(client: TestClient, headers: dict[str, str]) -> None:
    before = _list(client, headers)
    not_a_picture = base64.b64encode(b"plain text").decode()

    url = _url(client, headers, "Crédit Rivage")
    for target, body, status, code in [
        (url, {"name": "Autre", "logo": not_a_picture}, 422, "RULE_LOGO_INVALID_IMAGE"),
        (f"{_URL}/inconnue", {"name": "Autre"}, 404, "INSTITUTION_NOT_FOUND"),
    ]:
        response = client.patch(target, json=body, headers=headers)
        assert (response.status_code, response.json()["error"]["code"]) == (status, code)
    assert client.patch(url, json={"name": "  "}, headers=headers).status_code == 422

    assert _list(client, headers) == before


def test_another_users_institutions_are_out_of_reach(
    client: TestClient, headers: dict[str, str]
) -> None:
    mine = _edit(
        client, headers, institution="Crédit Rivage", name="Crédit Rivage", logo=_picture()
    )
    intruder = register(client, "bastien@example.com")
    create_account(client, intruder, institution="Crédit Rivage")

    assert _logo(client, intruder, mine).status_code == 404
    edit = client.patch(f"{_URL}/{mine['id']}", json={"name": "Prise"}, headers=intruder)
    assert edit.status_code == 404
    theirs = _edit(client, intruder, institution="Crédit Rivage", name="Autre banque")
    assert theirs["logo_updated_at"] is None
    assert _list(client, headers) == [mine]


def test_a_backup_carries_the_logos_and_a_reset_deletes_them(
    client: TestClient, headers: dict[str, str]
) -> None:
    institution = _edit(
        client, headers, institution="Crédit Rivage", name="Crédit Rivage", logo=_picture()
    )
    picture = _logo(client, headers, institution).content
    archive = client.post("/api/v1/backup/export", headers=headers).content

    assert client.post("/api/v1/database/reset", headers=headers).status_code == 200
    assert _logo(client, headers, institution).status_code == 404

    restored = client.post(
        "/api/v1/backup/restore",
        headers=headers,
        files={"file": ("sauvegarde.bastide", archive, "application/zip")},
    )
    assert restored.status_code == 200, restored.json()
    assert _list(client, headers) == [institution]
    assert _logo(client, headers, institution).content == picture
