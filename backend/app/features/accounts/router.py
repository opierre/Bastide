"""Account endpoints: user-scoped CRUD with archive-on-delete."""

from datetime import date
from typing import Annotated

from fastapi import APIRouter, Depends, Query, status

from app.core.clock import get_today
from app.features.accounts.deps import (
    get_account_overview_service,
    get_account_service,
    get_settlement_rule_service,
)
from app.features.accounts.overview import AccountOverviewService, rule_read
from app.features.accounts.schemas import (
    AccountCreate,
    AccountOverview,
    AccountRead,
    AccountUpdate,
    CardSettlementStatus,
    SettlementRuleSaved,
    SettlementRuleState,
    SettlementRuleWrite,
)
from app.features.accounts.service import AccountService
from app.features.accounts.settlement_rule import SettlementRuleService
from app.features.auth.deps import get_current_user
from app.features.auth.models import User

router = APIRouter(prefix="/api/v1/accounts", tags=["accounts"])


@router.get("", response_model=list[AccountRead])
async def list_accounts(
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(get_today)],
    ofx_account_id: Annotated[
        str | None,
        Query(description="Return only the account carrying this bank account id (OFX ACCTID)."),
    ] = None,
) -> list[AccountRead]:
    """List the caller's non-archived accounts.

    Filtered by `ofx_account_id`, this answers "which account is this statement
    for" exactly: zero or one result. An archived match is still returned — it
    still owns that id, and reporting it as free would only lead to a conflict
    on create.
    """
    return service.reads(user.id, as_of, ofx_account_id)


# Before `/{account_id}`, which would otherwise take `settlement-status` for an account id.
@router.get("/settlement-status", response_model=CardSettlementStatus)
async def settlement_status(
    rules: Annotated[SettlementRuleService, Depends(get_settlement_rule_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> CardSettlementStatus:
    """The deferred cards whose purchases may not count exactly once, and what each lacks."""
    return rules.status(user.id)


@router.post("", response_model=AccountRead, status_code=status.HTTP_201_CREATED)
async def create_account(
    payload: AccountCreate,
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(get_today)],
) -> AccountRead:
    """Open a new account; currency defaults to the caller's unless the payload declares one."""
    return service.read(service.create(user, payload), as_of)


@router.get("/{account_id}/overview", response_model=AccountOverview)
async def get_account_overview(
    account_id: str,
    service: Annotated[AccountService, Depends(get_account_service)],
    overviews: Annotated[AccountOverviewService, Depends(get_account_overview_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(get_today)],
) -> AccountOverview:
    """The account detail page's figures: balance history, 12-month stats, card settlement."""
    account = service.get(user.id, account_id)
    return overviews.overview(account, service.read(account, as_of), as_of)


@router.patch("/{account_id}", response_model=AccountRead)
async def update_account(
    account_id: str,
    payload: AccountUpdate,
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(get_today)],
) -> AccountRead:
    """Patch mutable account fields."""
    return service.read(service.update(user.id, account_id, payload), as_of)


@router.delete("/{account_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_account(
    account_id: str,
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(get_today)],
) -> None:
    """Archive an account (never hard-deletes)."""
    service.archive(user.id, account_id, as_of)


@router.get("/{account_id}/settlement-rule", response_model=SettlementRuleState)
async def get_settlement_rule(
    account_id: str,
    service: Annotated[AccountService, Depends(get_account_service)],
    rules: Annotated[SettlementRuleService, Depends(get_settlement_rule_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> SettlementRuleState:
    """A deferred card's settlement rule, and the pattern proposed for it."""
    card = service.get(user.id, account_id)
    suggested = rules.suggest(card)
    rule = rules.rule_for(card)
    pattern = rule.pattern if rule is not None else suggested
    match_type = rule.match_type if rule is not None else "contains"
    return SettlementRuleState(
        rule=rule_read(rule) if rule is not None else None,
        suggested_pattern=suggested,
        suggested_applies_from=(
            rules.suggest_applies_from(card, match_type, pattern) if pattern else None
        ),
    )


@router.put("/{account_id}/settlement-rule", response_model=SettlementRuleSaved)
async def put_settlement_rule(
    account_id: str,
    payload: SettlementRuleWrite,
    service: Annotated[AccountService, Depends(get_account_service)],
    rules: Annotated[SettlementRuleService, Depends(get_settlement_rule_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> SettlementRuleSaved:
    """Create or replace a deferred card's settlement rule, and file what it already matches."""
    card = service.get(user.id, account_id)
    rule, moved = rules.save(card, payload.match_type, payload.pattern, payload.applies_from)
    return SettlementRuleSaved(rule=rule_read(rule), recategorized_count=moved)
