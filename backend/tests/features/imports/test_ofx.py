"""Importing OFX/QFX statements: parsing variants, dedup, balance reconciliation, failures."""

from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from tests.api import register
from tests.factories import create_account

FIXTURES = Path(__file__).resolve().parent.parent.parent / "fixtures" / "imports"
MULTI_ACCOUNT = FIXTURES / "sample_sgml_multi_account.ofx"


def _upload(
    client: TestClient,
    headers: dict[str, str],
    account_id: str,
    content: Path | bytes,
    filename: str = "releve.ofx",
    statement: str | None = None,
):
    data = {"account_id": account_id}
    if statement is not None:
        data["statement"] = statement
    raw = content.read_bytes() if isinstance(content, Path) else content
    return client.post(
        "/api/v1/imports",
        headers=headers,
        data=data,
        files={"file": (filename, raw, "application/octet-stream")},
    )


def _account(client: TestClient, headers: dict[str, str], account_id: str) -> dict:
    return client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()["account"]


def _batch(client: TestClient, headers: dict[str, str], batch_id: str) -> dict:
    """One batch, as the import history shows it."""
    history = client.get("/api/v1/imports", headers=headers).json()
    return next(batch for batch in history if batch["id"] == batch_id)


def _rows(client: TestClient, headers: dict[str, str], account_id: str) -> list[dict]:
    response = client.get(
        "/api/v1/transactions", params={"account_id": account_id}, headers=headers
    )
    return sorted(response.json()["items"], key=lambda row: row["booked_date"])


def _statement(rows: list[tuple[str, int]], declared: tuple[int, str] | None = None) -> bytes:
    """An SGML statement holding ``rows`` (ISO date, minor units) and an optional `LEDGERBAL`."""

    def amount(minor: int) -> str:
        return f"{'-' if minor < 0 else ''}{abs(minor) // 100}.{abs(minor) % 100:02d}"

    records = "".join(
        f"<STMTTRN><TRNTYPE>OTHER<DTPOSTED>{booked.replace('-', '')}<TRNAMT>{amount(minor)}"
        f"<FITID>{booked}{minor}<NAME>OPERATION TEST</STMTTRN>"
        for booked, minor in rows
    )
    balance = (
        f"<LEDGERBAL><BALAMT>{amount(declared[0])}<DTASOF>{declared[1].replace('-', '')}"
        "</LEDGERBAL>"
        if declared is not None
        else ""
    )
    return f"<OFX><BANKTRANLIST>{records}</BANKTRANLIST>{balance}</OFX>".encode()


def _history(client: TestClient, headers: dict[str, str], account_id: str) -> list[tuple]:
    overview = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()
    return [(point["as_of"], point["balance_minor"]) for point in overview["balance_history"]]


def _one_row(name_and_memo: bytes) -> bytes:
    return b"<OFX><STMTTRN><DTPOSTED>20240410<TRNAMT>-8.20" + name_and_memo + b"</STMTTRN></OFX>"


@pytest.mark.parametrize(
    ("content", "expected"),
    [
        # OFX 1.x SGML
        (
            FIXTURES / "sample_sgml.ofx",
            [
                ("2024-01-05", -4250, "CARTE ACHAT SUPERMARCHE", None),
                ("2024-01-15", 150_000, None, None),
            ],
        ),
        # OFX 2.x XML
        (FIXTURES / "sample_xml.ofx", [(None, -1990, None, None), (None, 7500, None, None)]),
        # QFX with Quicken extras: the memo stays out of the description.
        (
            FIXTURES / "sample.qfx",
            [(None, -820, "PRLV ABONNEMENT", "Abonnement mensuel")],
        ),
        # Latin-1
        (FIXTURES / "sample_latin1.ofx", [(None, None, "CAFÉ DE PARIS ÉTÉ", None)]),
        # A memo-only record: the memo is the description.
        (_one_row(b"<MEMO>Frais de tenue"), [(None, -820, "Frais de tenue", None)]),
        # A memo echoing the name, or a placeholder dot, says nothing.
        (_one_row(b"<NAME>CARREFOUR<MEMO>CARREFOUR"), [(None, None, "CARREFOUR", None)]),
        (_one_row(b"<NAME>CARREFOUR<MEMO>."), [(None, None, "CARREFOUR", None)]),
        # A memo that says something is kept, spaces collapsed.
        (_one_row(b"<NAME>CARREFOUR<MEMO>Retrait  DAB 12"), [(None, None, None, "Retrait DAB 12")]),
    ],
)
def test_an_imported_statement_reads_back_as_canonical_transactions(
    client: TestClient, content: Path | bytes, expected: list[tuple]
) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    response = _upload(client, headers, account_id, content)

    assert response.status_code == 201
    assert response.json()["status"] == "success"
    rows = _rows(client, headers, account_id)
    assert len(rows) == len(expected)
    for row, (booked, amount, description, memo) in zip(rows, expected, strict=True):
        assert row["currency"] == "EUR"
        assert isinstance(row["amount_minor"], int)
        if booked is not None:
            assert row["booked_date"] == booked
        if amount is not None:
            assert row["amount_minor"] == amount
        if description is not None:
            assert description in row["description_clean"]
        assert row["memo"] == memo or (memo is None and row["memo"] in (None, ""))


def test_a_first_import_takes_the_declared_balance_and_a_reimport_adds_nothing(
    client: TestClient,
) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    first = _upload(client, headers, account_id, FIXTURES / "sample_sgml.ofx")

    assert first.status_code == 201
    body = first.json()
    assert (body["source_format"], body["status"]) == ("ofx", "success")
    assert (body["transaction_count"], body["new_count"], body["duplicate_count"]) == (2, 2, 0)
    assert (body["period_start"], body["period_end"]) == ("2024-01-05", "2024-01-15")
    # LEDGERBAL says 1 457.50 after +1 457.50 of movement: the account opened at 0, and the
    # 1 000.00 typed at creation is corrected away. Nothing to compare yet: no mismatch.
    account = _account(client, headers, account_id)
    assert (account["opening_balance_minor"], account["balance_minor"]) == (0, 145_750)
    assert body["balance_mismatch_minor"] is None

    again = _upload(client, headers, account_id, FIXTURES / "sample_sgml.ofx")
    assert again.json()["id"] == body["id"]
    assert _account(client, headers, account_id)["balance_minor"] == 145_750
    assert len(_rows(client, headers, account_id)) == 2
    history = client.get("/api/v1/imports", headers=headers).json()
    assert [batch["id"] for batch in history] == [body["id"]]


def test_an_overlapping_statement_skips_the_rows_already_held(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    _upload(client, headers, account_id, FIXTURES / "sample_sgml.ofx")

    response = _upload(client, headers, account_id, FIXTURES / "sample_sgml_overlap.ofx")

    body = response.json()
    assert (body["transaction_count"], body["new_count"], body["duplicate_count"]) == (2, 1, 1)
    assert _account(client, headers, account_id)["balance_minor"] == 145_750 - 1_200


@pytest.mark.parametrize(
    ("fixture", "opening", "balance"),
    [
        # No DTASOF: the last booked date stands in. 380.00 declared, 80.00 moved.
        ("sample_sgml_no_dtasof.ofx", 30_000, 38_000),
        # No balance declared: the typed opening balance stays.
        ("sample_xml.ofx", 100_000, 100_000 - 1_990 + 7_500),
    ],
)
def test_a_first_import_without_a_full_declared_balance(
    client: TestClient, fixture: str, opening: int, balance: int
) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    _upload(client, headers, account_id, FIXTURES / fixture)

    account = _account(client, headers, account_id)
    assert (account["opening_balance_minor"], account["balance_minor"]) == (opening, balance)


@pytest.mark.parametrize(
    ("fixture", "balance", "mismatch", "as_of"),
    [
        ("sample_sgml_second_matching.ofx", 145_750 - 5_000, None, None),
        # February declares 2 000.00, which the rows held do not reach: a gap the user never
        # imported. The opening balance stays; the gap is surfaced on the batch.
        ("sample_sgml_later_month.ofx", 145_750 - 5_000, 200_000 - (145_750 - 5_000), "2024-02-29"),
    ],
)
def test_a_later_statement_reports_a_gap_instead_of_rewriting_history(
    client: TestClient, fixture: str, balance: int, mismatch: int | None, as_of: str | None
) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    _upload(client, headers, account_id, FIXTURES / "sample_sgml.ofx", "jan.ofx")

    response = _upload(client, headers, account_id, FIXTURES / fixture)

    account = _account(client, headers, account_id)
    assert (account["opening_balance_minor"], account["balance_minor"]) == (0, balance)
    assert response.json()["balance_mismatch_minor"] == mismatch
    assert response.json()["balance_mismatch_as_of"] == as_of


def test_filling_a_gap_settles_its_mismatch_and_the_balances_after_it(
    client: TestClient,
) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    _upload(client, headers, account_id, FIXTURES / "sample_sgml.ofx", "jan.ofx")
    after_gap = _upload(client, headers, account_id, FIXTURES / "sample_sgml_after_gap.ofx").json()
    assert after_gap["balance_mismatch_minor"] == -5_000
    assert after_gap["balance_mismatch_as_of"] == "2024-04-30"

    feb = _upload(client, headers, account_id, FIXTURES / "sample_sgml_second_matching.ofx").json()

    assert feb["balance_mismatch_minor"] is None
    settled = _batch(client, headers, after_gap["id"])
    assert (settled["balance_mismatch_minor"], settled["balance_mismatch_as_of"]) == (None, None)
    assert _account(client, headers, account_id)["balance_minor"] == 147_750
    history = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()
    march = next(p for p in history["balance_history"] if p["as_of"] == "2024-03-31")
    assert march["balance_minor"] == 145_750 - 5_000 - 3_000


def test_a_file_that_is_not_ofx_records_a_failed_batch(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    response = _upload(client, headers, account_id, FIXTURES / "not_ofx.txt", "not_ofx.txt")

    assert response.status_code == 201
    body = response.json()
    assert body["status"] == "failed"
    assert body["error_message"]
    assert (body["transaction_count"], body["new_count"]) == (0, 0)
    assert _account(client, headers, account_id)["balance_minor"] == 100_000


def test_each_statement_of_a_multi_account_file_lands_in_its_own_account(
    client: TestClient,
) -> None:
    headers = register(client)
    checking_id = create_account(client, headers)
    savings_id = create_account(client, headers)

    checking = _upload(client, headers, checking_id, MULTI_ACCOUNT, "all.ofx", "0001234567")
    savings = _upload(client, headers, savings_id, MULTI_ACCOUNT, "all.ofx", "0007654321")

    assert checking.json()["id"] != savings.json()["id"]
    assert (checking.json()["new_count"], savings.json()["new_count"]) == (2, 1)
    assert _account(client, headers, checking_id)["balance_minor"] == 145_750
    assert _account(client, headers, savings_id)["balance_minor"] == 520_000


@pytest.mark.parametrize(
    ("account", "statement", "status", "code"),
    [
        ("mine", None, 422, "IMPORT_STATEMENT_REQUIRED"),
        ("mine", "999", 422, "IMPORT_STATEMENT_NOT_FOUND"),
        ("unknown", "0001234567", 404, "ACCOUNT_NOT_FOUND"),
    ],
)
def test_an_import_with_no_target_statement_or_account_is_refused(
    client: TestClient, account: str, statement: str | None, status: int, code: str
) -> None:
    headers = register(client)
    account_id = create_account(client, headers) if account == "mine" else "does-not-exist"

    response = _upload(client, headers, account_id, MULTI_ACCOUNT, "all.ofx", statement)

    assert (response.status_code, response.json()["error"]["code"]) == (status, code)


# Booking: the cache, the month-end snapshots and earlier mismatches move together, in order.

_SPRING = _statement(
    [("2025-01-10", 200_000), ("2025-03-05", -45_000), ("2025-04-12", -12_050)],
    declared=(300_000, "2025-04-20"),
)
# Opening derived from the declared balance: 3 000.00 − 1 429.50 of movement.
_SPRING_OPENING = 300_000 - (200_000 - 45_000 - 12_050)


@pytest.mark.today(date(2025, 6, 15))
def test_a_first_import_over_several_months_reads_back_month_by_month(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)

    first = _upload(client, headers, account_id, _SPRING).json()

    expected = [
        ("2025-01-31", _SPRING_OPENING + 200_000),
        # February has no row: it carries January forward.
        ("2025-02-28", _SPRING_OPENING + 200_000),
        ("2025-03-31", _SPRING_OPENING + 155_000),
        ("2025-04-30", 300_000),
        ("2025-05-31", 300_000),
        ("2025-06-15", 300_000),
    ]
    assert _account(client, headers, account_id)["opening_balance_minor"] == _SPRING_OPENING
    assert _history(client, headers, account_id) == expected

    again = _upload(client, headers, account_id, _SPRING, "copie.ofx").json()

    assert again["id"] == first["id"]
    assert _account(client, headers, account_id)["balance_minor"] == 300_000
    assert _history(client, headers, account_id) == expected


@pytest.mark.today(date(2025, 6, 15))
def test_an_earlier_statement_moves_every_balance_after_it(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    _upload(client, headers, account_id, _SPRING, "printemps.ofx")

    # One row before the account's first, one inside a month already closed.
    earlier = _upload(
        client, headers, account_id, _statement([("2024-12-20", -5_000), ("2025-02-14", -2_500)])
    ).json()

    assert earlier["new_count"] == 2
    assert _account(client, headers, account_id)["opening_balance_minor"] == _SPRING_OPENING
    assert _account(client, headers, account_id)["balance_minor"] == 292_500
    assert _history(client, headers, account_id) == [
        ("2024-12-31", _SPRING_OPENING - 5_000),
        ("2025-01-31", _SPRING_OPENING + 195_000),
        ("2025-02-28", _SPRING_OPENING + 192_500),
        ("2025-03-31", _SPRING_OPENING + 147_500),
        ("2025-04-30", 292_500),
        ("2025-05-31", 292_500),
        ("2025-06-15", 292_500),
    ]


@pytest.mark.today(date(2025, 6, 15))
def test_a_mismatch_shrinks_as_the_missing_rows_arrive_then_clears(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    _upload(
        client, headers, account_id, _statement([("2025-01-10", 100_000)], (100_000, "2025-01-31"))
    )
    april = _upload(
        client, headers, account_id, _statement([("2025-04-08", -10_000)], (80_000, "2025-04-30"))
    ).json()
    assert (april["balance_mismatch_minor"], april["balance_mismatch_as_of"]) == (
        -10_000,
        "2025-04-30",
    )

    _upload(client, headers, account_id, _statement([("2025-02-03", -4_000)]))
    partly = _batch(client, headers, april["id"])
    assert (partly["balance_mismatch_minor"], partly["balance_mismatch_as_of"]) == (
        -6_000,
        "2025-04-30",
    )

    _upload(client, headers, account_id, _statement([("2025-03-17", -6_000)]))
    settled = _batch(client, headers, april["id"])
    assert (settled["balance_mismatch_minor"], settled["balance_mismatch_as_of"]) == (None, None)
    assert ("2025-04-30", 80_000) in _history(client, headers, account_id)


def test_an_opening_balance_edit_updates_every_statement_s_mismatch(client: TestClient) -> None:
    headers = register(client)
    account_id = create_account(client, headers)
    jan, silent, march = (
        _upload(client, headers, account_id, content).json()["id"]
        for content in (
            _statement([("2025-01-10", 100_000)], (150_000, "2025-01-31")),
            _statement([("2025-02-05", -10_000)]),
            # The ledger holds 300.00 more than this statement declares.
            _statement([("2025-03-05", -20_000)], (90_000, "2025-03-31")),
        )
    )

    def mismatches() -> list[tuple[int | None, str | None]]:
        batches = [_batch(client, headers, batch_id) for batch_id in (jan, silent, march)]
        return [(b["balance_mismatch_minor"], b["balance_mismatch_as_of"]) for b in batches]

    assert mismatches() == [(None, None), (None, None), (-30_000, "2025-03-31")]

    edited = client.patch(
        f"/api/v1/accounts/{account_id}", json={"opening_balance_minor": 20_000}, headers=headers
    )

    # March now agrees; the first statement, which set the opening balance, no longer does.
    assert edited.json()["balance_minor"] == 90_000
    assert mismatches() == [(30_000, "2025-01-31"), (None, None), (None, None)]
