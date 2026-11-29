"""Importing OFX/QFX statements: parsing variants, dedup, balance reconciliation, failures."""

from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from tests.api import register

FIXTURES = Path(__file__).resolve().parent.parent.parent / "fixtures" / "imports"
MULTI_ACCOUNT = FIXTURES / "sample_sgml_multi_account.ofx"

ACCOUNT_PAYLOAD = {
    "name": "Compte courant",
    "type": "checking",
    "institution": "BNP Paribas",
    "opening_balance_minor": 100_000,
}


def _create_account(client: TestClient, headers: dict[str, str]) -> str:
    return client.post("/api/v1/accounts", json=ACCOUNT_PAYLOAD, headers=headers).json()["id"]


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
    return client.get(f"/api/v1/accounts/{account_id}", headers=headers).json()


def _rows(client: TestClient, headers: dict[str, str], account_id: str) -> list[dict]:
    response = client.get(
        "/api/v1/transactions", params={"account_id": account_id}, headers=headers
    )
    return sorted(response.json()["items"], key=lambda row: row["booked_date"])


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
    account_id = _create_account(client, headers)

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
    account_id = _create_account(client, headers)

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
    assert client.get(f"/api/v1/imports/{body['id']}", headers=headers).json() == history[0]


def test_an_overlapping_statement_skips_the_rows_already_held(client: TestClient) -> None:
    headers = register(client)
    account_id = _create_account(client, headers)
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
    account_id = _create_account(client, headers)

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
    account_id = _create_account(client, headers)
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
    account_id = _create_account(client, headers)
    _upload(client, headers, account_id, FIXTURES / "sample_sgml.ofx", "jan.ofx")
    after_gap = _upload(client, headers, account_id, FIXTURES / "sample_sgml_after_gap.ofx").json()
    assert after_gap["balance_mismatch_minor"] == -5_000
    assert after_gap["balance_mismatch_as_of"] == "2024-04-30"

    feb = _upload(client, headers, account_id, FIXTURES / "sample_sgml_second_matching.ofx").json()

    assert feb["balance_mismatch_minor"] is None
    settled = client.get(f"/api/v1/imports/{after_gap['id']}", headers=headers).json()
    assert (settled["balance_mismatch_minor"], settled["balance_mismatch_as_of"]) == (None, None)
    assert _account(client, headers, account_id)["balance_minor"] == 147_750
    history = client.get(f"/api/v1/accounts/{account_id}/overview", headers=headers).json()
    march = next(p for p in history["balance_history"] if p["as_of"] == "2024-03-31")
    assert march["balance_minor"] == 145_750 - 5_000 - 3_000


def test_a_file_that_is_not_ofx_records_a_failed_batch(client: TestClient) -> None:
    headers = register(client)
    account_id = _create_account(client, headers)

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
    checking_id = _create_account(client, headers)
    savings_id = _create_account(client, headers)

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
    account_id = _create_account(client, headers) if account == "mine" else "does-not-exist"

    response = _upload(client, headers, account_id, MULTI_ACCOUNT, "all.ofx", statement)

    assert (response.status_code, response.json()["error"]["code"]) == (status, code)
