"""Tests for full backup export, inspect and restore."""

import io
import json
import shutil
import zipfile
from collections.abc import Callable, Iterator
from datetime import UTC, date, datetime
from pathlib import Path
from typing import Any, cast

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from sqlalchemy import inspect, select, update
from sqlalchemy.orm import Session

from app import __version__
from app.core.db import get_db
from app.core.seed import seed_categories
from app.features.accounts.models import Account, AccountBalanceSnapshot
from app.features.auth.models import User
from app.features.categories.models import Category
from app.features.categorization.models import CategorizationRun
from app.features.goals.models import Goal, GoalAllocation, GoalImage
from app.features.imports.models import ImportBatch
from app.features.institutions.models import InstitutionLogo
from app.features.institutions.repository import institution_named
from app.features.mortgages.models import Mortgage, MortgageSimulation
from app.features.networth.models import DeclaredBalance
from app.features.placements.models import (
    Investment,
    InvestmentMovement,
    InvestmentValuation,
)
from app.features.properties.models import Property
from app.features.recurring.models import (
    RecurringMerchantAlias,
    RecurringMergeDismissal,
    RecurringOccurrence,
    RecurringSeries,
)
from app.features.rules.models import CategorizationRule, RuleLogo, RulePackImport
from app.features.rules.packs.runs import PackImportRunStore, get_pack_import_run_store
from app.features.transactions.models import Transaction
from tests.api import register as _register
from tests.db import open_session
from tests.features.rules.packs.helpers import entry, pack
from tests.migrations import engine_with_foreign_keys
from tests.runs import RunLauncherSpy

PLACEMENT_MEMBERS = (
    "investments.jsonl",
    "investment_movements.jsonl",
    "investment_valuations.jsonl",
)

PATRIMOINE_MEMBERS = (
    "properties.jsonl",
    "mortgages.jsonl",
    "mortgage_simulations.jsonl",
)


def _session(tmp_path: Path) -> Session:
    """A session on the `client` fixture's temp database."""
    return open_session(tmp_path / "test.db")


def _seed(db: Session, email: str) -> dict[str, str]:
    """Give the user one of everything; returns the ids the tests assert on."""
    user = db.scalars(select(User).where(User.email == email)).one()
    system = db.scalars(select(Category).where(Category.user_id.is_(None))).first()
    assert system is not None
    category = Category(
        user_id=user.id,
        parent_id=system.id,
        name="Vélo",
        kind="expense",
        icon="bike",
        color="cat1",
    )
    account = Account(
        user_id=user.id,
        name="Compte courant",
        type="checking",
        institution=institution_named(db, user.id, "Banque Exemple"),
        currency="EUR",
        opening_balance_minor=100_000,
        cached_balance_minor=95_766,
    )
    db.add_all([category, account])
    db.flush()
    batch = ImportBatch(
        user_id=user.id,
        account_id=account.id,
        source_format="ofx",
        file_name="releve.ofx",
        file_hash="a" * 64,
        period_start=date(2026, 8, 1),
        period_end=date(2026, 8, 31),
        transaction_count=1,
        new_count=1,
        duplicate_count=0,
        status="completed",
        declared_balance_minor=95_000,
        declared_balance_as_of=date(2026, 8, 31),
        balance_mismatch_minor=-766,
        balance_mismatch_as_of=date(2026, 8, 31),
    )
    db.add(batch)
    db.flush()
    transaction = Transaction(
        account_id=account.id,
        import_batch_id=batch.id,
        booked_date=date(2026, 8, 14),
        amount_minor=-4_234,
        currency="EUR",
        description_raw="CB DECATHLON",
        description_clean="Decathlon",
        category_id=category.id,
        categorization_source="user",
        needs_review=False,
        dedup_hash="b" * 64,
    )
    rule = CategorizationRule(
        user_id=user.id,
        priority=1,
        match_field="description",
        match_type="contains",
        pattern="DECATHLON",
        category_id=category.id,
    )
    goal = Goal(
        user_id=user.id,
        name="Vacances",
        target_minor=150_000,
        currency="EUR",
        status="active",
    )
    run = CategorizationRun(user_id=user.id, trigger="manual", status="completed")
    db.add_all([transaction, rule, goal, run])
    db.flush()
    db.add(GoalAllocation(goal_id=goal.id, amount_minor=20_000, allocated_on=date(2026, 8, 20)))
    db.commit()
    return {"user": user.id, "account": account.id, "transaction": transaction.id}


def _seed_patrimoine(db: Session, user_id: str) -> dict[str, str]:
    """A property with the loan that financed it, and a simulation."""
    home = Property(
        user_id=user_id,
        label="Résidence principale",
        kind="primary_residence",
        market_value_minor=32_000_000,
        valued_on=date(2026, 6, 1),
    )
    db.add(home)
    db.flush()
    loan = Mortgage(
        user_id=user_id,
        label="Résidence principale",
        lender=institution_named(db, user_id, "Crédit Rivage"),
        property_id=home.id,
        kind="mortgage",
        repayment_type="constant_payment",
        principal_minor=25_000_000,
        annual_rate_bps=345,
        term_months=300,
        first_payment_date=date(2024, 3, 5),
        status="active",
    )
    db.add_all(
        [
            loan,
            MortgageSimulation(
                user_id=user_id,
                label="T3 Nantes",
                property_price_minor=28_000_000,
                down_payment_minor=4_000_000,
                principal_minor=26_000_000,
                annual_rate_bps=330,
                insurance_monthly_minor=3_800,
                term_months=240,
                upfront_fees_minor=150_000,
            ),
        ]
    )
    db.commit()
    return {"property": home.id, "mortgage": loan.id}


def _export(client: TestClient, headers: dict[str, str]) -> bytes:
    response = client.post("/api/v1/backup/export", headers=headers)
    assert response.status_code == 200
    return response.content


def _upload(client: TestClient, path: str, headers: dict[str, str], content: bytes) -> Any:
    return client.post(
        f"/api/v1/backup/{path}",
        headers=headers,
        files={"file": ("sauvegarde.bastide", content, "application/zip")},
    )


def _rewrite(content: bytes, **changes: Any) -> bytes:
    """Copy an archive, replacing members (`name=bytes`) and manifest keys (`manifest={...}`)."""
    manifest_changes = changes.pop("manifest", {})
    source = zipfile.ZipFile(io.BytesIO(content))
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as target:
        for member in source.namelist():
            data = source.read(member)
            if member == "manifest.json":
                data = json.dumps({**json.loads(data), **manifest_changes}).encode()
            target.writestr(member, changes.get(member.replace(".", "_"), data))
    return buffer.getvalue()


def test_export_writes_a_manifest_and_one_jsonl_per_table(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")

    response = client.post("/api/v1/backup/export", headers=headers)

    assert response.status_code == 200
    assert response.headers["content-type"] == "application/zip"
    summary = json.loads(response.headers["x-backup-summary"])
    assert summary["counts"] == {
        "accounts": 1,
        "transactions": 1,
        "categories": 1,
        "rules": 1,
        "recurring": 0,
        "goals": 1,
        "mortgages": 0,
        "properties": 0,
        "simulations": 0,
        "investments": 0,
    }
    archive = zipfile.ZipFile(io.BytesIO(response.content))
    manifest = json.loads(archive.read("manifest.json"))
    assert manifest["format"] == "bastide-backup"
    assert manifest["format_version"] == 1
    assert manifest["currency"] == "EUR"
    assert "users.jsonl" not in archive.namelist()
    assert "auth_tokens.jsonl" not in archive.namelist()
    transactions = [json.loads(line) for line in archive.read("transactions.jsonl").splitlines()]
    assert transactions[0]["id"] == ids["transaction"]
    # Money stays signed integer minor units through the file.
    assert transactions[0]["amount_minor"] == -4_234
    assert isinstance(transactions[0]["amount_minor"], int)


def test_only_a_confirmed_export_records_the_last_backup_time(client: TestClient) -> None:
    headers = _register(client, "amelie@example.com")

    summary = json.loads(
        client.post("/api/v1/backup/export", headers=headers).headers["x-backup-summary"]
    )
    # The file may still fail to write on the app's side: the export alone stamps nothing.
    assert client.get("/api/v1/settings", headers=headers).json()["last_backup_at"] is None

    confirmed = client.post(
        "/api/v1/backup/exported",
        headers=headers,
        json={"exported_at": summary["exported_at"]},
    )

    assert confirmed.status_code == 204
    last = client.get("/api/v1/settings", headers=headers).json()["last_backup_at"]
    assert last[:19] == summary["exported_at"][:19]


def test_confirming_an_export_needs_a_time_with_its_zone(client: TestClient) -> None:
    headers = _register(client, "amelie@example.com")

    response = client.post(
        "/api/v1/backup/exported",
        headers=headers,
        json={"exported_at": "2026-03-14T09:30:00"},
    )

    assert response.status_code == 422
    assert client.get("/api/v1/settings", headers=headers).json()["last_backup_at"] is None


def test_export_carries_only_the_callers_rows(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    _register(client, "bruno@example.com")
    with _session(tmp_path) as db:
        _seed(db, "bruno@example.com")

    archive = zipfile.ZipFile(io.BytesIO(_export(client, headers)))

    for member in ("accounts.jsonl", "transactions.jsonl", "categories.jsonl", "goals.jsonl"):
        assert archive.read(member) == b""


def test_inspect_summarises_without_touching_data(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        _seed(db, "amelie@example.com")
    content = _export(client, headers)

    response = _upload(client, "inspect", headers, content)

    assert response.status_code == 200
    body = response.json()
    assert body["counts"]["transactions"] == 1
    assert body["format_version"] == 1
    assert body["currency"] == "EUR"


def test_restore_replaces_the_users_data_with_the_archive(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
    content = _export(client, headers)
    # Diverge after the export: one extra account, and the original one removed from the list.
    with _session(tmp_path) as db:
        db.add(
            Account(
                user_id=ids["user"],
                name="Livret A",
                type="savings",
                institution=institution_named(db, ids["user"], "Banque Exemple"),
                currency="EUR",
                opening_balance_minor=0,
                cached_balance_minor=0,
            )
        )
        db.commit()

    response = _upload(client, "restore", headers, content)

    assert response.status_code == 200
    with _session(tmp_path) as db:
        accounts = db.scalars(select(Account).where(Account.user_id == ids["user"])).all()
        assert [account.id for account in accounts] == [ids["account"]]
        transaction = db.get(Transaction, ids["transaction"])
        assert transaction is not None
        assert transaction.amount_minor == -4_234
        assert len(db.scalars(select(GoalAllocation)).all()) == 1


def test_backup_round_trips_the_patrimoine_tables(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        user_id = db.scalars(select(User.id).where(User.email == "amelie@example.com")).one()
        ids = _seed_patrimoine(db, user_id)
    content = _export(client, headers)

    archive = zipfile.ZipFile(io.BytesIO(content))
    manifest = json.loads(archive.read("manifest.json"))
    for member in PATRIMOINE_MEMBERS:
        assert manifest["tables"][member.removesuffix(".jsonl")] == 1

    response = _upload(client, "restore", headers, content)
    assert response.status_code == 200
    counts = response.json()["counts"]
    assert {key: counts[key] for key in ("mortgages", "properties", "simulations")} == {
        "mortgages": 1,
        "properties": 1,
        "simulations": 1,
    }

    with _session(tmp_path) as db:
        loan = db.get(Mortgage, ids["mortgage"])
        assert loan is not None
        assert loan.property_id == ids["property"]
        assert loan.annual_rate_bps == 345
        assert db.get(Property, ids["property"]) is not None
        assert len(db.scalars(select(MortgageSimulation)).all()) == 1


def test_restore_keeps_the_install_s_last_backup_time(client: TestClient) -> None:
    headers = _register(client, "amelie@example.com")
    content = _export(client, headers)
    exported_at = json.loads(zipfile.ZipFile(io.BytesIO(content)).read("manifest.json"))[
        "exported_at"
    ]
    client.post("/api/v1/backup/exported", headers=headers, json={"exported_at": exported_at})
    before = client.get("/api/v1/settings", headers=headers).json()["last_backup_at"]
    assert before is not None

    _upload(client, "restore", headers, content)

    assert client.get("/api/v1/settings", headers=headers).json()["last_backup_at"] == before


def test_restore_keeps_the_install_s_update_check(client: TestClient) -> None:
    headers = _register(client, "amelie@example.com")
    client.get("/api/v1/settings", headers=headers)
    content = _export(client, headers)  # taken with the update check off
    client.patch("/api/v1/settings", json={"update_check_enabled": True}, headers=headers)

    _upload(client, "restore", headers, content)

    settings = client.get("/api/v1/settings", headers=headers).json()
    assert settings["update_check_enabled"] is True


def test_restore_keeps_the_profile_s_avatar(client: TestClient) -> None:
    """The avatar is profile, not data: an archive, old or new, never carries a preset key, so
    no hue preset from before the category slots can come back through a restore."""
    headers = _register(client, "amelie@example.com")
    choice_url = "/api/v1/auth/me/avatar-choice"
    client.put(choice_url, headers=headers, json={"avatar": "preset:cat3"})
    content = _export(client, headers)
    with zipfile.ZipFile(io.BytesIO(content)) as archive:
        assert not any(b"preset:" in archive.read(member) for member in archive.namelist())
    client.put(choice_url, headers=headers, json={"avatar": "preset:cat5"})

    assert _upload(client, "restore", headers, content).status_code == 200

    me = client.get("/api/v1/auth/me", headers=headers).json()["user"]
    assert me["avatar"] == "preset:cat5"


def test_restore_leaves_other_users_untouched(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    _register(client, "bruno@example.com")
    with _session(tmp_path) as db:
        bruno = _seed(db, "bruno@example.com")
    content = _export(client, headers)

    assert _upload(client, "restore", headers, content).status_code == 200

    with _session(tmp_path) as db:
        assert db.get(Account, bruno["account"]) is not None
        assert db.get(Transaction, bruno["transaction"]) is not None


def test_restore_rejects_a_newer_format_before_touching_data(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
    newer = _rewrite(_export(client, headers), manifest={"format_version": 2})

    for path in ("inspect", "restore"):
        response = _upload(client, path, headers, newer)
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "BACKUP_TOO_NEW"

    with _session(tmp_path) as db:
        assert db.get(Account, ids["account"]) is not None


@pytest.mark.parametrize("content", [b"not a zip", b""])
def test_restore_rejects_a_file_that_is_not_an_archive(client: TestClient, content: bytes) -> None:
    headers = _register(client, "amelie@example.com")

    response = _upload(client, "restore", headers, content)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "BACKUP_INVALID"


def test_restore_rejects_another_currency(client: TestClient) -> None:
    content = _export(client, _register(client, "amelie@example.com"))
    headers = _register(client, "bruno@example.com", currency="usd")

    response = _upload(client, "inspect", headers, content)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "BACKUP_CURRENCY_MISMATCH"


def test_restore_rolls_back_on_a_dangling_reference(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
    content = _export(client, headers)
    line = json.loads(zipfile.ZipFile(io.BytesIO(content)).read("transactions.jsonl"))
    line["account_id"] = "00000000-0000-0000-0000-000000000000"
    crafted = _rewrite(content, transactions_jsonl=json.dumps(line).encode())

    response = _upload(client, "restore", headers, crafted)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "BACKUP_INVALID"
    with _session(tmp_path) as db:
        # The delete that preceded the failing row was rolled back with it.
        assert db.get(Transaction, ids["transaction"]) is not None
        assert db.get(Account, ids["account"]) is not None


def test_restore_rejects_a_float_amount(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        _seed(db, "amelie@example.com")
    content = _export(client, headers)
    line = json.loads(zipfile.ZipFile(io.BytesIO(content)).read("transactions.jsonl"))
    line["amount_minor"] = -42.34
    crafted = _rewrite(content, transactions_jsonl=json.dumps(line).encode())

    response = _upload(client, "restore", headers, crafted)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "BACKUP_INVALID"


def test_restore_rejects_a_category_colour_that_is_not_a_hue_slot(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        _seed(db, "amelie@example.com")
    content = _export(client, headers)
    line = json.loads(zipfile.ZipFile(io.BytesIO(content)).read("categories.jsonl"))
    line["color"] = "#8B5CF6"
    crafted = _rewrite(content, categories_jsonl=json.dumps(line).encode())

    response = _upload(client, "restore", headers, crafted)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "BACKUP_INVALID"


@pytest.fixture
def move_to_a_new_computer(
    client: TestClient, tmp_path: Path, schema_template: Path
) -> Iterator[Callable[[], None]]:
    """Point the app at a fresh install: an empty database, with a catalog seeded on its own."""
    db_path = tmp_path / "new-computer.db"
    shutil.copyfile(schema_template, db_path)
    engine = engine_with_foreign_keys(db_path)

    def new_session() -> Iterator[Session]:
        with Session(engine) as db:
            yield db

    def move() -> None:
        with Session(engine) as db:
            seed_categories(db)
        cast(FastAPI, client.app).dependency_overrides[get_db] = new_session

    yield move
    engine.dispose()


def test_a_user_changing_computers_finds_their_categories_and_rules_back(
    client: TestClient, move_to_a_new_computer: Callable[[], None]
) -> None:
    def categories(headers: dict[str, str]) -> dict[str, dict[str, Any]]:
        rows = client.get("/api/v1/categories", headers=headers).json()
        return {row["name"]: row for row in rows}

    old = _register(client, "amelie@example.com")
    garden = {
        "name": "Jardin",
        "kind": "expense",
        "parent_id": categories(old)["category.leisure"]["id"],
        "icon": "house",
        "color": "cat5",
    }
    assert client.post("/api/v1/categories", json=garden, headers=old).status_code == 201
    rule = {
        "priority": 1,
        "match_field": "merchant",
        "match_type": "contains",
        "pattern": "EPICERIE LUNE",
        "category_id": categories(old)["category.food.groceries"]["id"],
    }
    assert client.post("/api/v1/rules", json=rule, headers=old).status_code == 201
    backup = _export(client, old)

    move_to_a_new_computer()
    new = _register(client, "amelie@example.com")
    response = _upload(client, "restore", new, backup)

    assert response.status_code == 200, response.json()
    restored = categories(new)
    assert restored["Jardin"]["parent_id"] == restored["category.leisure"]["id"]
    rules = client.get("/api/v1/rules", headers=new).json()
    assert [(row["pattern"], row["category_id"]) for row in rules] == [
        ("EPICERIE LUNE", restored["category.food.groceries"]["id"])
    ]


def test_restore_into_another_user_conflicts_while_the_source_still_exists(
    client: TestClient, tmp_path: Path
) -> None:
    amelie = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        _seed(db, "amelie@example.com")
    content = _export(client, amelie)
    bruno = _register(client, "bruno@example.com")

    response = _upload(client, "restore", bruno, content)

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "BACKUP_CONFLICT"


def test_restore_is_refused_while_a_run_is_in_flight(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
    content = _export(client, headers)
    with _session(tmp_path) as db:
        db.add(CategorizationRun(user_id=ids["user"], trigger="manual", status="running"))
        db.commit()

    response = _upload(client, "restore", headers, content)

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "BACKUP_RUN_ACTIVE"


def test_restore_is_refused_while_a_rule_pack_import_is_in_flight(
    client: TestClient, launcher: RunLauncherSpy
) -> None:
    store = PackImportRunStore()
    cast(FastAPI, client.app).dependency_overrides[get_pack_import_run_store] = lambda: store
    headers = _register(client, "amelie@example.com")
    content = _export(client, headers)
    started = client.post(
        "/api/v1/rules/packs/import-runs",
        json={"pack": pack(entry("EPICERIE LUNE"))},
        headers=headers,
    )
    assert started.status_code == 202, started.text

    response = _upload(client, "restore", headers, content)

    assert response.status_code == 409
    assert response.json()["error"]["code"] == "BACKUP_RUN_ACTIVE"
    launcher.drain()
    assert _upload(client, "restore", headers, content).status_code == 200


def test_backup_round_trips_a_card_settled_from_a_later_account(
    client: TestClient, tmp_path: Path
) -> None:
    # The card is moved to an account opened after it, so it is stored before the account it
    # points at: a restore writing rows in that order would find the reference dangling.
    headers = _register(client, "amelie@example.com")

    def create(name: str, type_: str, settlement_account_id: str | None = None) -> str:
        response = client.post(
            "/api/v1/accounts",
            json={
                "name": name,
                "type": type_,
                "institution": "BNP",
                "opening_balance_minor": 0,
                "settlement_account_id": settlement_account_id,
            },
            headers=headers,
        )
        assert response.status_code == 201, response.json()
        return response.json()["id"]

    first = create("Courant", "checking")
    card = create("Carte", "deferred_card", first)
    later = create("Joint", "checking")
    client.patch(f"/api/v1/accounts/{card}", json={"settlement_account_id": later}, headers=headers)

    response = _upload(client, "restore", headers, _export(client, headers))

    assert response.status_code == 200, response.json()
    with _session(tmp_path) as db:
        restored = db.get(Account, card)
        assert restored is not None
        assert restored.settlement_account_id == later


def _seed_placement(db: Session, user_id: str, transaction_id: str) -> dict[str, str]:
    """A placement with a payment linked to an imported transfer, and a declared value."""
    pea = Investment(
        user_id=user_id,
        name="PEA Bourse",
        institution=institution_named(db, user_id, "Banque Exemple"),
        envelope="pea",
        opened_on=date(2023, 3, 10),
        currency="EUR",
    )
    db.add(pea)
    db.flush()
    payment = InvestmentMovement(
        investment_id=pea.id,
        occurred_on=date(2026, 8, 14),
        amount_minor=4_234,
        currency="EUR",
        note="Versement",
        transaction_id=transaction_id,
    )
    withdrawal = InvestmentMovement(
        investment_id=pea.id, occurred_on=date(2026, 8, 20), amount_minor=-1_000, currency="EUR"
    )
    value = InvestmentValuation(
        investment_id=pea.id, valued_on=date(2026, 8, 31), value_minor=3_500, currency="EUR"
    )
    db.add_all([payment, withdrawal, value])
    db.commit()
    return {"investment": pea.id, "payment": payment.id, "withdrawal": withdrawal.id}


def test_backup_round_trips_placements_with_their_link(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
        placement = _seed_placement(db, ids["user"], ids["transaction"])
    content = _export(client, headers)

    archive = zipfile.ZipFile(io.BytesIO(content))
    manifest = json.loads(archive.read("manifest.json"))
    assert {
        name: manifest["tables"][name.removesuffix(".jsonl")] for name in PLACEMENT_MEMBERS
    } == {
        "investments.jsonl": 1,
        "investment_movements.jsonl": 2,
        "investment_valuations.jsonl": 1,
    }
    movements = [
        json.loads(line) for line in archive.read("investment_movements.jsonl").splitlines()
    ]
    assert sorted(m["amount_minor"] for m in movements) == [-1_000, 4_234]
    assert all(isinstance(m["amount_minor"], int) for m in movements)

    response = _upload(client, "restore", headers, content)

    assert response.status_code == 200, response.json()
    assert response.json()["counts"]["investments"] == 1
    with _session(tmp_path) as db:
        assert db.get(Investment, placement["investment"]) is not None
        payment = db.get(InvestmentMovement, placement["payment"])
        assert payment is not None
        assert payment.transaction_id == ids["transaction"]
        withdrawal = db.get(InvestmentMovement, placement["withdrawal"])
        assert withdrawal is not None
        assert withdrawal.amount_minor == -1_000
        assert len(db.scalars(select(InvestmentValuation)).all()) == 1


def test_restore_rejects_a_movement_linked_to_a_missing_transaction(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
        _seed_placement(db, ids["user"], ids["transaction"])
    content = _export(client, headers)
    archive = zipfile.ZipFile(io.BytesIO(content))
    movements = [
        json.loads(line) for line in archive.read("investment_movements.jsonl").splitlines()
    ]
    for movement in movements:
        if movement["transaction_id"] is not None:
            movement["transaction_id"] = "00000000-0000-0000-0000-000000000000"
    crafted = _rewrite(
        content,
        investment_movements_jsonl="\n".join(json.dumps(m) for m in movements).encode(),
    )

    response = _upload(client, "restore", headers, crafted)

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "BACKUP_INVALID"
    with _session(tmp_path) as db:
        assert len(db.scalars(select(InvestmentMovement)).all()) == 2


def _add_import(db: Session, user_id: str, at: datetime, *, status: str = "success") -> None:
    """One more import batch on the user's first account, run at `at`."""
    account = db.scalars(select(Account).where(Account.user_id == user_id)).first()
    assert account is not None
    db.add(
        ImportBatch(
            user_id=user_id,
            account_id=account.id,
            source_format="ofx",
            file_name="releve-2.ofx",
            file_hash=at.isoformat().ljust(64, "0")[:64],
            period_start=date(2026, 9, 1),
            period_end=date(2026, 9, 30),
            transaction_count=0,
            new_count=0,
            duplicate_count=0,
            status=status,
            imported_at=at,
        )
    )
    db.commit()


def _date_imports(db: Session, at: datetime) -> None:
    """Move every import batch so far to `at`, so the test decides which one is latest."""
    db.execute(update(ImportBatch).values(imported_at=at))
    db.commit()


def test_export_and_inspect_carry_the_latest_import(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
        _date_imports(db, datetime(2026, 9, 2, 8, tzinfo=UTC))
        _add_import(db, ids["user"], datetime(2026, 9, 18, 9, 30, tzinfo=UTC))
        # A failed import brought no data: it is not the latest import.
        _add_import(db, ids["user"], datetime(2026, 9, 20, tzinfo=UTC), status="failed")

    response = client.post("/api/v1/backup/export", headers=headers)

    summary = json.loads(response.headers["x-backup-summary"])
    assert summary["last_import_at"].startswith("2026-09-18T09:30:00")
    manifest = json.loads(zipfile.ZipFile(io.BytesIO(response.content)).read("manifest.json"))
    assert manifest["last_import_at"].startswith("2026-09-18T09:30:00")
    inspected = _upload(client, "inspect", headers, response.content).json()
    assert inspected["last_import_at"].startswith("2026-09-18T09:30:00")


def test_database_summary_is_the_restores_current_column(
    client: TestClient, tmp_path: Path
) -> None:
    headers = _register(client, "amelie@example.com")
    _register(client, "bruno@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
        _date_imports(db, datetime(2026, 9, 2, 8, tzinfo=UTC))
        _add_import(db, ids["user"], datetime(2026, 9, 18, 9, 30, tzinfo=UTC))
        # Another user's later import is not the caller's.
        _seed(db, "bruno@example.com")

    response = client.get("/api/v1/database/summary", headers=headers)

    assert response.status_code == 200
    body = response.json()
    assert body["app_version"] == __version__
    assert body["last_import_at"].startswith("2026-09-18T09:30:00")
    # Counted as an archive of the same data would be, and only the caller's rows.
    assert (
        body["counts"]
        == json.loads(
            client.post("/api/v1/backup/export", headers=headers).headers["x-backup-summary"]
        )["counts"]
    )
    assert body["counts"]["transactions"] == 1
    assert body["counts"]["accounts"] == 1


def test_database_summary_of_an_empty_profile_has_no_import(client: TestClient) -> None:
    headers = _register(client, "amelie@example.com")

    body = client.get("/api/v1/database/summary", headers=headers).json()

    assert body["last_import_at"] is None
    assert set(body["counts"].values()) == {0}


_NOW = datetime(2026, 8, 31, 12, tzinfo=UTC)


def _seed_the_rest(db: Session, ids: dict[str, str]) -> None:
    """A row in each table `_seed`, `_seed_patrimoine` and `_seed_placement` leave empty."""
    user_id, account_id = ids["user"], ids["account"]
    rules = select(CategorizationRule.id).where(CategorizationRule.user_id == user_id)
    rule_id = db.scalars(rules).one()
    goal_id = db.scalars(select(Goal.id).where(Goal.user_id == user_id)).one()
    series = RecurringSeries(
        user_id=user_id,
        account_id=account_id,
        merchant_key="streamco",
        label="StreamCo",
        cadence="monthly",
        median_interval_days=30,
        expected_amount_minor=-1_399,
        currency="EUR",
        first_seen_date=date(2026, 6, 14),
        last_seen_date=date(2026, 8, 14),
        next_expected_date=date(2026, 9, 13),
        occurrence_count=3,
        status="active",
    )
    db.add(series)
    db.flush()
    png = bytes(range(16))  # stored and served back as-is: any bytes do
    db.add_all(
        [
            AccountBalanceSnapshot(
                account_id=account_id, period_end=date(2026, 7, 31), balance_minor=100_000
            ),
            InstitutionLogo(
                institution_id=institution_named(db, user_id, "Banque Exemple").id,
                image=png,
                content_type="image/png",
                updated_at=_NOW,
            ),
            RuleLogo(rule_id=rule_id, image=png, content_type="image/png", updated_at=_NOW),
            RulePackImport(user_id=user_id, builtin_id="fr-banques"),
            RecurringOccurrence(series_id=series.id, transaction_id=ids["transaction"]),
            RecurringMerchantAlias(
                user_id=user_id,
                account_id=account_id,
                series_id=series.id,
                merchant_key="stream co",
            ),
            RecurringMergeDismissal(
                user_id=user_id,
                first_account_id=account_id,
                first_key="cafe du port",
                second_account_id=account_id,
                second_key="streamco",
            ),
            GoalImage(goal_id=goal_id, image=png, content_type="image/png", updated_at=_NOW),
            DeclaredBalance(
                user_id=user_id, period_end=date(2025, 12, 31), amount_minor=80_000, currency="EUR"
            ),
        ]
    )
    db.commit()


def test_backup_round_trips_every_user_table(client: TestClient, tmp_path: Path) -> None:
    headers = _register(client, "amelie@example.com")
    with _session(tmp_path) as db:
        ids = _seed(db, "amelie@example.com")
        _seed_patrimoine(db, ids["user"])
        _seed_placement(db, ids["user"], ids["transaction"])
        _seed_the_rest(db, ids)
        schema = set(inspect(db.get_bind()).get_table_names())
    content = _export(client, headers)
    archive = zipfile.ZipFile(io.BytesIO(content))
    tables = json.loads(archive.read("manifest.json"))["tables"]

    # Every table but the profile's is archived, without a list to keep up to date; the seed
    # gives each one a row, so a new table fails here until it is seeded and round-trips.
    assert set(tables) == schema - {"users", "auth_tokens", "user_avatars", "alembic_version"}
    assert [name for name, count in tables.items() if count == 0] == []

    assert _upload(client, "restore", headers, content).status_code == 200

    again = zipfile.ZipFile(io.BytesIO(_export(client, headers)))
    for name in tables:
        if name == "user_settings":
            continue  # carries the install's last-backup time, which each export moves
        member = f"{name}.jsonl"
        assert sorted(again.read(member).splitlines()) == sorted(
            archive.read(member).splitlines()
        ), name
