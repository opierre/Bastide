"""Seed data for tests: the shared helpers every feature's tests build their rows with.

Two kinds. Rows an endpoint writes (an account, a category) are created through the API, as a
user would. Ledger rows no endpoint writes as given (a transaction booked on a chosen day, in a
chosen category) are inserted straight into the client's SQLite file, as an import would.

The test engines enforce foreign keys like the app's, so a row can only point at a user, account
or import batch that exists — a random uuid in its place now fails the insert.
"""

from datetime import date
from pathlib import Path
from uuid import uuid4

from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.features.accounts.models import Account
from app.features.auth.models import User
from app.features.imports.models import ImportBatch
from app.features.institutions.repository import institution_named
from app.features.transactions.models import Transaction
from tests.db import open_session

ACCOUNT_PAYLOAD = {
    "name": "Compte courant",
    "type": "checking",
    "institution": "BNP Paribas",
    "opening_balance_minor": 100_000,
}

CATEGORY_PAYLOAD = {
    "name": "Courses",
    "kind": "expense",
    "icon": "shopping_cart",
    "color": "cat3",
}


def create_account(client: TestClient, headers: dict[str, str], **overrides: object) -> str:
    """Open an account through the API and return its id."""
    response = client.post(
        "/api/v1/accounts", json={**ACCOUNT_PAYLOAD, **overrides}, headers=headers
    )
    assert response.status_code == 201, response.json()
    return str(response.json()["id"])


def create_category(client: TestClient, headers: dict[str, str], **overrides: object) -> str:
    """Create a category through the API and return its id."""
    response = client.post(
        "/api/v1/categories", json={**CATEGORY_PAYLOAD, **overrides}, headers=headers
    )
    assert response.status_code == 201, response.json()
    return str(response.json()["id"])


def insert_transaction(
    tmp_path: Path,
    account_id: str,
    *,
    booked_date: date = date(2026, 1, 15),
    amount_minor: int = -1000,
    description_clean: str = "PAIEMENT CARREFOUR MARKET",
    merchant: str | None = None,
    category_id: str | None = None,
    categorization_source: str | None = None,
    needs_review: bool | None = None,
) -> str:
    """Book one row straight into the client's SQLite file, in an import batch of its own.

    A row given a category is filed by the user unless said otherwise; one without waits for
    review. Returns the transaction's id.
    """
    session = open_session(tmp_path / "test.db")
    try:
        account = session.get(Account, account_id)
        assert account is not None, account_id
        batch = make_import_batch(
            session,
            account,
            file_name="test.ofx",
            period_start=booked_date,
            period_end=booked_date,
            transaction_count=1,
            new_count=1,
        )
        transaction = Transaction(
            account_id=account_id,
            import_batch_id=batch.id,
            booked_date=booked_date,
            amount_minor=amount_minor,
            currency="EUR",
            description_raw=description_clean,
            description_clean=description_clean,
            merchant=merchant,
            category_id=category_id,
            categorization_source=categorization_source
            or ("user" if category_id is not None else "uncategorized"),
            needs_review=category_id is None if needs_review is None else needs_review,
            dedup_hash=f"dedup-{uuid4()}",
        )
        session.add(transaction)
        session.commit()
        return transaction.id
    finally:
        session.close()


def make_user(db: Session) -> User:
    """Persist a user with a unique email."""
    user = User(
        email=f"{uuid4()}@example.test",
        password_hash="hash",
        display_name=f"camille-{uuid4().hex[:8]}",
        locale="fr",
        currency="EUR",
    )
    db.add(user)
    db.flush()
    return user


def make_account(db: Session, **overrides: object) -> Account:
    """Persist an account, owned by a fresh user unless `user_id` is given."""
    kwargs: dict[str, object] = {
        "name": "Compte courant",
        "type": "checking",
        "institution": "BNP Paribas",
        "currency": "EUR",
        "opening_balance_minor": 0,
        "cached_balance_minor": 0,
        "archived": False,
    }
    kwargs.update(overrides)
    if "user_id" not in kwargs:
        kwargs["user_id"] = make_user(db).id
    kwargs["institution"] = institution_named(
        db, str(kwargs["user_id"]), str(kwargs["institution"])
    )
    account = Account(**kwargs)
    db.add(account)
    db.flush()
    return account


def make_import_batch(db: Session, account: Account, **overrides: object) -> ImportBatch:
    """Persist a successful import batch into `account`."""
    kwargs: dict[str, object] = {
        "user_id": account.user_id,
        "account_id": account.id,
        "source_format": "ofx",
        "file_name": "jan.ofx",
        "file_hash": str(uuid4()),
        "period_start": date(2026, 1, 1),
        "period_end": date(2026, 1, 31),
        "transaction_count": 0,
        "new_count": 0,
        "duplicate_count": 0,
        "status": "success",
    }
    kwargs.update(overrides)
    batch = ImportBatch(**kwargs)
    db.add(batch)
    db.flush()
    return batch
