"""Account endpoints: user-scoped CRUD with archive-on-delete."""

from datetime import date, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, Query, status

from app.features.accounts import balance
from app.features.accounts.deps import (
    get_account_overview_service,
    get_account_service,
    get_settlement_rule_service,
)
from app.features.accounts.models import Account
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


def today() -> date:
    """The day figures are computed as of. A dependency so tests can pin it."""
    return date.today()


def _to_read(account: Account, service: AccountService, as_of: date) -> AccountRead:
    return _to_reads([account], service, as_of)[0]


def _to_reads(accounts: list[Account], service: AccountService, as_of: date) -> list[AccountRead]:
    last_dates = service.last_transaction_dates(accounts)
    last_imports = service.last_import_times(accounts)
    month_changes = service.month_changes(accounts, as_of)
    return [
        _read(
            account,
            last_dates.get(account.id),
            last_imports.get(account.id),
            month_changes.get(account.id, 0),
        )
        for account in accounts
    ]


def _read(
    account: Account,
    last_transaction_date: date | None,
    last_import_at: datetime | None,
    month_change_minor: int,
) -> AccountRead:
    return AccountRead(
        id=account.id,
        name=account.name,
        type=account.type,
        institution=account.institution,
        currency=account.currency,
        ofx_account_id=account.ofx_account_id,
        settlement_account_id=account.settlement_account_id,
        opening_balance_minor=account.opening_balance_minor,
        balance_minor=balance.current_balance(account),
        last_transaction_date=last_transaction_date,
        last_import_at=last_import_at,
        month_change_minor=month_change_minor,
        archived=account.archived,
        created_at=account.created_at,
        updated_at=account.updated_at,
    )


@router.get("", response_model=list[AccountRead])
async def list_accounts(
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(today)],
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
    if ofx_account_id is not None:
        match = service.find_by_ofx_account_id(user.id, ofx_account_id)
        return [_to_read(match, service, as_of)] if match is not None else []
    return _to_reads(service.list_for_user(user.id), service, as_of)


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
    as_of: Annotated[date, Depends(today)],
) -> AccountRead:
    """Open a new account; currency defaults to the caller's unless the payload declares one."""
    return _to_read(service.create(user, payload), service, as_of)


@router.get("/{account_id}", response_model=AccountRead)
async def get_account(
    account_id: str,
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(today)],
) -> AccountRead:
    """Fetch a single account, including its derived current balance."""
    return _to_read(service.get(user.id, account_id), service, as_of)


@router.get("/{account_id}/overview", response_model=AccountOverview)
async def get_account_overview(
    account_id: str,
    service: Annotated[AccountService, Depends(get_account_service)],
    overviews: Annotated[AccountOverviewService, Depends(get_account_overview_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(today)],
) -> AccountOverview:
    """The account detail page's figures: balance history, 12-month stats, card settlement."""
    account = service.get(user.id, account_id)
    return overviews.overview(account, _to_read(account, service, as_of), as_of)


@router.patch("/{account_id}", response_model=AccountRead)
async def update_account(
    account_id: str,
    payload: AccountUpdate,
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
    as_of: Annotated[date, Depends(today)],
) -> AccountRead:
    """Patch mutable account fields."""
    return _to_read(service.update(user.id, account_id, payload), service, as_of)


@router.delete("/{account_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_account(
    account_id: str,
    service: Annotated[AccountService, Depends(get_account_service)],
    user: Annotated[User, Depends(get_current_user)],
) -> None:
    """Archive an account (never hard-deletes)."""
    service.archive(user.id, account_id)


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
