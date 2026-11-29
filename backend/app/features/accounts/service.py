"""Business logic for account creation, updates, and archive-on-delete."""

from datetime import date, datetime, timedelta

from sqlalchemy.orm import Session

from app.core.errors import ConflictError, NotFoundError, ValidationError
from app.features.accounts.balance import net_flows, shift_opening_balance
from app.features.accounts.models import Account
from app.features.accounts.repository import AccountRepository
from app.features.accounts.schemas import AccountCreate, AccountUpdate
from app.features.auth.models import User


class AccountNotFoundError(NotFoundError):
    """Raised when an account doesn't exist or doesn't belong to the caller."""

    code = "ACCOUNT_NOT_FOUND"


class OfxAccountIdTakenError(ConflictError):
    """Raised when another of the user's accounts already carries that bank account id."""

    code = "ACCOUNT_OFX_ID_TAKEN"


class SettlementAccountRequiredError(ValidationError):
    """Raised when a deferred card is opened without the account its debit is drawn from."""

    code = "ACCOUNT_SETTLEMENT_ACCOUNT_REQUIRED"


class SettlementAccountInvalidError(ValidationError):
    """Raised when a settlement account is given that cannot settle this account.

    Not a card's own account to name one, or not another of the user's open, non-card
    accounts.
    """

    code = "ACCOUNT_SETTLEMENT_ACCOUNT_INVALID"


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
        # For the balance module: `update`'s opening-balance correction (cache + snapshot shift)
        # and the month's net flows. Everything else goes through the repository.
        self._db = db

    def list_for_user(self, user_id: str) -> list[Account]:
        """List a user's non-archived accounts."""
        return self._repository.list_by_user(user_id)

    def last_transaction_dates(self, accounts: list[Account]) -> dict[str, date]:
        """When each account last moved — what tells a dormant account from a live one."""
        return self._repository.last_booked_dates([account.id for account in accounts])

    def last_import_times(self, accounts: list[Account]) -> dict[str, datetime]:
        """When a statement last landed in each account; absent for one never imported into."""
        return self._repository.last_import_times([account.id for account in accounts])

    def month_changes(self, accounts: list[Account], today: date) -> dict[str, int]:
        """Each account's net movement since the first of ``today``'s month; absent when none."""
        return net_flows(self._db, accounts, after=today.replace(day=1) - timedelta(days=1))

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
            institution=data.institution,
            currency=(data.currency or user.currency).upper(),
            ofx_account_id=ofx_account_id,
            settlement_account_id=settlement_account_id,
            opening_balance_minor=data.opening_balance_minor,
            cached_balance_minor=data.opening_balance_minor,
        )
        return self._repository.add(account)

    def update(self, user_id: str, account_id: str, data: AccountUpdate) -> Account:
        """Patch mutable fields (name, type, institution, ofx_account_id, opening_balance_minor).

        `opening_balance_minor` is the manual escape hatch: imports derive it from a
        statement automatically (see the imports service), but a statement without a
        `LEDGERBAL` never yields one, and a bad first derivation needs a way back. Shifting
        it keeps the cache and every existing snapshot consistent rather than just patching
        the field.

        Raises:
            AccountNotFoundError: no such account, or it belongs to another user.
            OfxAccountIdTakenError: another account of this user already carries
                the given `ofx_account_id`.
            SettlementAccountInvalidError: a settlement account that cannot settle it.

        A card opened before settlement accounts existed has none; patching one in is how it
        gets it. An account that stops being a card drops it.
        """
        account = self.get(user_id, account_id)
        if data.name is not None:
            account.name = data.name
        if data.type is not None:
            account.type = data.type
        if data.institution is not None:
            account.institution = data.institution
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
        if data.opening_balance_minor is not None:
            shift_opening_balance(self._db, account, data.opening_balance_minor)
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

    def archive(self, user_id: str, account_id: str) -> None:
        """Archive an account. Never hard-deletes.

        Raises:
            AccountNotFoundError: no such account, or it belongs to another user.
        """
        account = self.get(user_id, account_id)
        account.archived = True
        self._repository.update(account)
