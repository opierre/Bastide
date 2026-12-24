"""Business logic for account creation, updates, and archive-on-delete."""

from datetime import date, timedelta

from sqlalchemy.orm import Session

from app.core.errors import ConflictError, NotFoundError, ValidationError
from app.features.accounts.balance import current_balance, net_flows
from app.features.accounts.ledger import Ledger
from app.features.accounts.models import Account
from app.features.accounts.repository import AccountRepository
from app.features.accounts.schemas import AccountCreate, AccountRead, AccountUpdate
from app.features.auth.models import User
from app.features.institutions.repository import institution_named


class AccountNotFoundError(NotFoundError):
    """Raised when an account doesn't exist or doesn't belong to the caller."""

    code = "ACCOUNT_NOT_FOUND"


class OfxAccountIdTakenError(ConflictError):
    """Raised when another of the user's accounts already carries that bank account id."""

    code = "ACCOUNT_OFX_ID_TAKEN"


class BalanceDeclaredError(ConflictError):
    """Raised when correcting the opening balance of an account whose statements declare one."""

    code = "ACCOUNT_BALANCE_DECLARED"


class SettlementAccountRequiredError(ValidationError):
    """Raised when a deferred card is opened without the account its debit is drawn from."""

    code = "ACCOUNT_SETTLEMENT_ACCOUNT_REQUIRED"


class SettlementAccountInvalidError(ValidationError):
    """Raised when a settlement account is given that cannot settle this account.

    Not a card's own account to name one, or not another of the user's open, non-card
    accounts.
    """

    code = "ACCOUNT_SETTLEMENT_ACCOUNT_INVALID"


class AccountSettlesCardsError(ConflictError):
    """Raised when archiving an account that still settles an open deferred card."""

    code = "ACCOUNT_SETTLES_CARDS"


def _normalize_ofx_account_id(value: str | None) -> str | None:
    """Trim, and treat a blank id as absent — an empty string identifies nothing."""
    if value is None:
        return None
    trimmed = value.strip()
    return trimmed or None


class AccountService:
    """Account CRUD, scoped to a user, plus archive-on-delete."""

    def __init__(self, repository: AccountRepository, db: Session) -> None:
        self._repository = repository
        # For naming an institution, and for the balance modules: `update`'s opening-balance
        # correction and the month's net flows. Everything else goes through the repository.
        self._db = db

    def reads(
        self, user_id: str, as_of: date, ofx_account_id: str | None = None
    ) -> list[AccountRead]:
        """The user's non-archived accounts as the API reads them.

        Filtered by ``ofx_account_id``, this answers "which account is this statement for"
        exactly: zero or one result. An archived match is still returned, since it still owns
        that id and reporting it as free would only lead to a conflict on create.
        """
        if ofx_account_id is None:
            return self._reads(self._repository.list_by_user(user_id), as_of)
        match = self.find_by_ofx_account_id(user_id, ofx_account_id)
        return self._reads([match], as_of) if match is not None else []

    def read(self, account: Account, as_of: date) -> AccountRead:
        """One account as the API reads it, with its balance and activity figures."""
        return self._reads([account], as_of)[0]

    def _reads(self, accounts: list[Account], as_of: date) -> list[AccountRead]:
        ids = [account.id for account in accounts]
        last_dates = self._repository.last_booked_dates(ids)
        last_imports = self._repository.last_import_times(ids)
        declared = self._repository.balance_declared_ids(ids)
        # Net movement since the first of ``as_of``'s month; absent when none.
        month_changes = net_flows(
            self._db, accounts, after=as_of.replace(day=1) - timedelta(days=1)
        )
        return [
            AccountRead(
                id=account.id,
                name=account.name,
                type=account.type,
                institution=account.institution.name,
                currency=account.currency,
                ofx_account_id=account.ofx_account_id,
                settlement_account_id=account.settlement_account_id,
                opening_balance_minor=account.opening_balance_minor,
                balance_minor=current_balance(account),
                balance_declared=account.id in declared,
                last_transaction_date=last_dates.get(account.id),
                last_import_at=last_imports.get(account.id),
                month_change_minor=month_changes.get(account.id, 0),
                archived=account.archived,
                created_at=account.created_at,
                updated_at=account.updated_at,
            )
            for account in accounts
        ]

    def get(self, user_id: str, account_id: str) -> Account:
        """Fetch a single account the user owns.

        Raises:
            AccountNotFoundError: no such account, or it belongs to another user.
        """
        account = self._repository.get_by_id_for_user(account_id, user_id)
        if account is None:
            raise AccountNotFoundError("Account not found.")
        return account

    def find_by_ofx_account_id(self, user_id: str, ofx_account_id: str) -> Account | None:
        """The user's account carrying this bank account id, or None.

        This is the exact answer to "does this statement's account already
        exist" — the id comes from the file itself, so unlike a bank name it
        needs no guessing.
        """
        normalized = _normalize_ofx_account_id(ofx_account_id)
        if normalized is None:
            return None
        return self._repository.get_by_ofx_account_id(normalized, user_id)

    def create(self, user: User, data: AccountCreate) -> Account:
        """Create an account with the cache seeded from its opening balance.

        Currency falls back to the user's, which is the answer for every
        account the user types by hand (one currency per user — see the
        multi-currency skill). A declared one wins over it: an account proposed by
        an OFX statement is denominated by that file's `CURDEF`, and storing the
        profile currency instead would relabel — not convert — every figure the
        import goes on to write.

        A deferred card must name the account its debit is drawn from: that is what makes
        the debit a transfer the app can place.

        Raises:
            OfxAccountIdTakenError: another account of this user already carries
                the given `ofx_account_id`.
            SettlementAccountRequiredError: a deferred card without a settlement account.
            SettlementAccountInvalidError: a settlement account that cannot settle it.
        """
        if data.type == "deferred_card" and data.settlement_account_id is None:
            raise SettlementAccountRequiredError(
                "A deferred card needs the account its debit is drawn from."
            )
        settlement_account_id = self._check_settlement_account(
            user.id, data.type, data.settlement_account_id, own_id=None
        )
        ofx_account_id = self._claim_ofx_account_id(user.id, data.ofx_account_id)
        account = Account(
            user_id=user.id,
            name=data.name,
            type=data.type,
            institution=institution_named(self._db, user.id, data.institution),
            currency=(data.currency or user.currency).upper(),
            ofx_account_id=ofx_account_id,
            settlement_account_id=settlement_account_id,
            opening_balance_minor=data.opening_balance_minor,
            cached_balance_minor=data.opening_balance_minor,
        )
        return self._repository.add(account)

    def update(self, user_id: str, account_id: str, data: AccountUpdate) -> Account:
        """Patch mutable fields (name, type, institution, ofx_account_id, opening_balance_minor).

        `opening_balance_minor` can only be corrected while no statement has declared a balance:
        from then on it is worked out from the statements.

        Raises:
            AccountNotFoundError: no such account, or it belongs to another user.
            OfxAccountIdTakenError: another account of this user already carries
                the given `ofx_account_id`.
            SettlementAccountInvalidError: a settlement account that cannot settle it.
            BalanceDeclaredError: another opening balance for an account whose statements
                declare one.

        A card opened before settlement accounts existed has none; patching one in is how it
        gets it. An account that stops being a card drops it.
        """
        account = self.get(user_id, account_id)
        if data.name is not None:
            account.name = data.name
        if data.type is not None:
            account.type = data.type
        if data.institution is not None:
            account.institution = institution_named(self._db, user_id, data.institution)
        if data.ofx_account_id is not None:
            account.ofx_account_id = self._claim_ofx_account_id(
                user_id, data.ofx_account_id, allow_account_id=account.id
            )
        if "settlement_account_id" in data.model_fields_set:
            account.settlement_account_id = self._check_settlement_account(
                user_id, account.type, data.settlement_account_id, own_id=account.id
            )
        if account.type != "deferred_card":
            account.settlement_account_id = None
        if data.opening_balance_minor not in (None, account.opening_balance_minor):
            if self._repository.balance_declared_ids([account.id]):
                raise BalanceDeclaredError("The balance comes from the account's statements.")
            Ledger(self._db).set_opening_balance(account, data.opening_balance_minor)
        return self._repository.update(account)

    def _check_settlement_account(
        self, user_id: str, account_type: str, value: str | None, own_id: str | None
    ) -> str | None:
        """The settlement account to store, checked: one of the user's open accounts, neither
        the card itself nor another card — a card is paid from where money is.

        Raises:
            SettlementAccountInvalidError: given for an account that is not a deferred card,
                or naming an account that cannot settle one.
        """
        if value is None:
            return None
        settling = self._repository.get_by_id_for_user(value, user_id)
        if (
            account_type != "deferred_card"
            or settling is None
            or settling.id == own_id
            or settling.archived
            or settling.type == "deferred_card"
        ):
            raise SettlementAccountInvalidError(
                "This account cannot settle the card.", details={"account_id": value}
            )
        return settling.id

    def _claim_ofx_account_id(
        self, user_id: str, value: str | None, allow_account_id: str | None = None
    ) -> str | None:
        """Normalize a bank account id and check no other account of the user holds it.

        Enforced here rather than left to the unique constraint so the caller
        gets the error envelope with a usable code instead of an integrity error.

        Raises:
            OfxAccountIdTakenError: the id belongs to another of the user's accounts.
        """
        normalized = _normalize_ofx_account_id(value)
        if normalized is None:
            return None
        existing = self._repository.get_by_ofx_account_id(normalized, user_id)
        if existing is not None and existing.id != allow_account_id:
            raise OfxAccountIdTakenError(
                "Another account already uses this bank account id.",
                details={"account_id": existing.id},
            )
        return normalized

    def archive(self, user_id: str, account_id: str, today: date) -> None:
        """Archive an account. Never hard-deletes.

        The first archive date is kept: net worth's past months count the account before it.

        Raises:
            AccountNotFoundError: no such account, or it belongs to another user.
            AccountSettlesCardsError: an open card is still settled from it; the user
                relinks the card first, as an archived account cannot settle one.
        """
        account = self.get(user_id, account_id)
        cards = [
            card
            for card in self._repository.list_by_user(user_id)
            if card.settlement_account_id == account.id
        ]
        if cards:
            raise AccountSettlesCardsError(
                "This account still settles a card.",
                details={"cards": [{"id": card.id, "name": card.name} for card in cards]},
            )
        account.archived = True
        account.archived_on = account.archived_on or today
        self._repository.update(account)
