"""FastAPI dependencies providing the accounts feature's services."""

from typing import Annotated

from fastapi import Depends
from sqlalchemy.orm import Session

from app.core.db import get_db
from app.features.accounts.overview import AccountOverviewService
from app.features.accounts.repository import AccountRepository
from app.features.accounts.service import AccountService
from app.features.accounts.settlement_rule import SettlementRuleService


def get_account_service(db: Annotated[Session, Depends(get_db)]) -> AccountService:
    """The request's `AccountService`; every feature that needs one depends on this."""
    return AccountService(AccountRepository(db), db)


def get_account_overview_service(
    db: Annotated[Session, Depends(get_db)],
) -> AccountOverviewService:
    """The request's `AccountOverviewService`."""
    return AccountOverviewService(db)


def get_settlement_rule_service(db: Annotated[Session, Depends(get_db)]) -> SettlementRuleService:
    """The request's `SettlementRuleService`."""
    return SettlementRuleService(db)
