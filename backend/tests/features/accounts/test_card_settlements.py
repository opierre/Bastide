"""Two deferred cards paid from one account: their figures, and what reading them costs."""

import re
from collections.abc import Generator, Iterator
from contextlib import contextmanager
from datetime import date
from typing import Any
from uuid import uuid4

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import event
from sqlalchemy.engine import Engine

from app.features.accounts.router import today
from tests.api import register as _register

TODAY = date(2026, 4, 10)

_CHECKING_OFX = b"""<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><CURDEF>EUR
<BANKACCTFROM><BANKID>13306<ACCTID>0009876543<ACCTTYPE>CHECKING</BANKACCTFROM>
<BANKTRANLIST>
<STMTTRN><TRNAMT>-300.00<DTPOSTED>20260105<FITID>K1<NAME>DEPENSES CARTE X4821 AU 04/01/26</STMTTRN>
<STMTTRN><TRNAMT>-120.00<DTPOSTED>20260107<FITID>K2<NAME>DEPENSES CARTE X7310 AU 06/01/26</STMTTRN>
<STMTTRN><TRNAMT>-250.00<DTPOSTED>20260205<FITID>K3<NAME>DEPENSES CARTE X4821 AU 04/02/26</STMTTRN>
<STMTTRN><TRNAMT>-100.00<DTPOSTED>20260330<FITID>K4<NAME>PRLV EDF</STMTTRN>
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>"""

_CARD_4821_OFX = b"""<OFX><CREDITCARDMSGSRSV1><CCSTMTTRNRS><CCSTMTRS><CURDEF>EUR
<CCACCTFROM><ACCTID>400000XXXXXX4821</CCACCTFROM>
<BANKTRANLIST>
<STMTTRN><TRNAMT>-250.00<DTPOSTED>20260115<FITID>A1<NAME>CAFE DU PORT</STMTTRN>
<STMTTRN><TRNAMT>-40.00<DTPOSTED>20260220<FITID>A2<NAME>LIBRAIRIE</STMTTRN>
</BANKTRANLIST></CCSTMTRS></CCSTMTTRNRS></CREDITCARDMSGSRSV1></OFX>"""

_CARD_7310_OFX = b"""<OFX><CREDITCARDMSGSRSV1><CCSTMTTRNRS><CCSTMTRS><CURDEF>EUR
<CCACCTFROM><ACCTID>400000XXXXXX7310</CCACCTFROM>
<BANKTRANLIST>
<STMTTRN><TRNAMT>-60.00<DTPOSTED>20260120<FITID>B1<NAME>BOULANGERIE</STMTTRN>
<STMTTRN><TRNAMT>-15.00<DTPOSTED>20260301<FITID>B2<NAME>PRESSE</STMTTRN>
</BANKTRANLIST></CCSTMTRS></CCSTMTTRNRS></CREDITCARDMSGSRSV1></OFX>"""

#: A read of a whole account's rows: every column, filtered on the account alone.
_LEDGER_SCAN = re.compile(
    r"^SELECT transactions\.id, .* FROM transactions "
    r"WHERE transactions\.account_id = \?( ORDER BY transactions\.booked_date)?$"
)


@pytest.fixture
def pinned(app: FastAPI, client: TestClient) -> Generator[TestClient]:
    """The client, with the overview computed as of `TODAY`."""
    app.dependency_overrides[today] = lambda: TODAY
    yield client


@contextmanager
def _ledger_scans(account_id: str) -> Iterator[list[str]]:
    """The full reads of ``account_id``'s rows the database receives inside the block."""
    scans: list[str] = []

    def _record(
        conn: Any, cursor: Any, statement: str, parameters: Any, context: Any, many: bool
    ) -> None:
        if _LEDGER_SCAN.match(" ".join(statement.split())) and tuple(parameters) == (account_id,):
            scans.append(statement)

    event.listen(Engine, "before_cursor_execute", _record)
    try:
        yield scans
    finally:
        event.remove(Engine, "before_cursor_execute", _record)


def _import(client: TestClient, headers: dict[str, str], account_id: str, content: bytes) -> None:
    response = client.post(
        "/api/v1/imports",
        headers=headers,
        data={"account_id": account_id},
        files={"file": (f"{uuid4()}.ofx", content, "application/octet-stream")},
    )
    assert response.status_code == 201, response.json()


def _account(client: TestClient, headers: dict[str, str], **fields: object) -> str:
    body = {"institution": "Caisse Locale", "opening_balance_minor": 0, **fields}
    response = client.post("/api/v1/accounts", json=body, headers=headers)
    assert response.status_code == 201, response.json()
    return response.json()["id"]


def _setup(client: TestClient) -> tuple[dict[str, str], str, str, str]:
    """A checking account paying two cards, each with its settlement rule saved."""
    headers = _register(client, "amelie@example.com")
    checking = _account(client, headers, name="Courant", type="checking")
    cards = []
    for digits, statement in (("4821", _CARD_4821_OFX), ("7310", _CARD_7310_OFX)):
        card = _account(
            client,
            headers,
            name=f"Carte {digits}",
            type="deferred_card",
            ofx_account_id=f"400000XXXXXX{digits}",
            settlement_account_id=checking,
        )
        _import(client, headers, card, statement)
        cards.append(card)
    _import(client, headers, checking, _CHECKING_OFX)
    for card, digits in zip(cards, ("4821", "7310"), strict=True):
        response = client.put(
            f"/api/v1/accounts/{card}/settlement-rule",
            json={"pattern": f"DEPENSES CARTE X{digits}"},
            headers=headers,
        )
        assert response.status_code == 200, response.json()
    return headers, checking, cards[0], cards[1]


def test_two_cards_on_one_paying_account(pinned: TestClient) -> None:
    headers, checking, first, second = _setup(pinned)

    with _ledger_scans(checking) as scans:
        response = pinned.get(f"/api/v1/accounts/{checking}/overview", headers=headers)
    assert response.status_code == 200, response.json()

    assert response.json()["linked_cards"] == [
        {
            "id": first,
            "name": "Carte 4821",
            "institution": "Caisse Locale",
            "card_last_digits": "4821",
            "cycle_amount_minor": -4000,
            "next_debit_date": "2026-03-05",
            "issue": None,
        },
        {
            "id": second,
            "name": "Carte 7310",
            "institution": "Caisse Locale",
            "card_last_digits": "7310",
            "cycle_amount_minor": -7500,
            "next_debit_date": "2026-02-07",
            # A January purchase no debit settled, well past the paying account's latest row.
            "issue": "unsettled",
        },
    ]
    # The cards' settlements come from the rows their rules filed, not from the whole ledger.
    assert scans == []


def test_the_settlement_status_never_reads_the_whole_paying_account(pinned: TestClient) -> None:
    headers, checking, _, second = _setup(pinned)

    with _ledger_scans(checking) as scans:
        response = pinned.get("/api/v1/accounts/settlement-status", headers=headers)
    assert response.status_code == 200, response.json()

    assert response.json()["cards"] == [
        {
            "account_id": second,
            "issue": "unsettled",
            "amount_minor": -6000,
            "count": 1,
            "since": "2026-01-20",
        }
    ]
    assert scans == []


def test_rows_filed_before_a_pattern_edit_stay_settlements(pinned: TestClient) -> None:
    headers, checking, first, _ = _setup(pinned)
    # The bank renames the debit: the new pattern no longer matches January's and February's.
    response = pinned.put(
        f"/api/v1/accounts/{first}/settlement-rule",
        json={"pattern": "ECHEANCE CARTE 4821"},
        headers=headers,
    )
    assert response.status_code == 200, response.json()

    response = pinned.get(f"/api/v1/accounts/{checking}/overview", headers=headers)
    assert response.status_code == 200, response.json()

    card = next(card for card in response.json()["linked_cards"] if card["id"] == first)
    assert card["cycle_amount_minor"] == -4000
    assert card["next_debit_date"] == "2026-03-05"
    assert card["issue"] is None
