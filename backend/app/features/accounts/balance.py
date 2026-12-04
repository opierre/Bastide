"""The account balance rule, implemented once: cache deltas, balances at a date, month-end series.

The ledger (`transactions`) is the source of truth; `Account.cached_balance_minor` is a
maintained-by-delta cache so normal reads are O(1). A balance at any other date follows one rule:
the nearest snapshot at or before that date (or the opening balance when there is none), plus the
rows booked since. The account detail curve, the net-worth series and the import checks all read
it from here, so they cannot disagree. See the database skill for the full balance strategy.
"""

from collections.abc import Sequence
from datetime import date

from sqlalchemy import func, or_, select, update
from sqlalchemy.orm import Session

from app.core.months import first_of_month, last_of_month, month_index
from app.features.accounts.models import Account, AccountBalanceSnapshot
from app.features.transactions.ledger import bucket_key, month_bucket
from app.features.transactions.models import Transaction


def current_balance(account: Account) -> int:
    """The account's current balance, read straight from the cache. O(1) — no query."""
    return account.cached_balance_minor


def current_balances(accounts: Sequence[Account]) -> dict[str, int]:
    """`account_id` → its current balance, for every account given; see `current_balance`.

    Read from the cache like `current_balance`, so no query whatever the number of accounts.
    """
    return {account.id: current_balance(account) for account in accounts}


def apply_delta(account: Account, delta_minor: int) -> None:
    """Adjust ``cached_balance_minor`` by a signed delta.

    Callers must apply this inside the same DB transaction as the ledger insert/edit/delete
    that produced the delta, so the cache never drifts from the ledger it derives from.
    """
    account.cached_balance_minor += delta_minor


def balances_at(db: Session, accounts: Sequence[Account], as_of: date) -> dict[str, int]:
    """`account_id` → its balance at the end of ``as_of``, for every account given.

    Each is the nearest snapshot at or before ``as_of`` plus the rows booked after it, or the
    opening balance plus every row up to ``as_of`` when the account has no such snapshot. Two
    queries whatever the number of accounts, each bounded by the latest snapshot rather than
    summing the whole ledger.
    """
    if not accounts:
        return {}
    ids = [account.id for account in accounts]
    latest = (
        select(
            AccountBalanceSnapshot.account_id,
            func.max(AccountBalanceSnapshot.period_end).label("period_end"),
        )
        .where(
            AccountBalanceSnapshot.account_id.in_(ids),
            AccountBalanceSnapshot.period_end <= as_of,
        )
        .group_by(AccountBalanceSnapshot.account_id)
        .subquery()
    )
    snapshots = dict(
        db.execute(
            select(AccountBalanceSnapshot.account_id, AccountBalanceSnapshot.balance_minor).join(
                latest,
                (AccountBalanceSnapshot.account_id == latest.c.account_id)
                & (AccountBalanceSnapshot.period_end == latest.c.period_end),
            )
        )
        .tuples()
        .all()
    )
    rows_since = dict(
        db.execute(
            select(Transaction.account_id, func.sum(Transaction.amount_minor))
            .outerjoin(latest, latest.c.account_id == Transaction.account_id)
            .where(
                Transaction.account_id.in_(ids),
                Transaction.booked_date <= as_of,
                or_(latest.c.period_end.is_(None), Transaction.booked_date > latest.c.period_end),
            )
            .group_by(Transaction.account_id)
        )
        .tuples()
        .all()
    )
    return {
        account.id: snapshots.get(account.id, account.opening_balance_minor)
        + int(rows_since.get(account.id) or 0)
        for account in accounts
    }


def balance_at(db: Session, account: Account, as_of: date) -> int:
    """One account's balance at the end of ``as_of``; see `balances_at`."""
    return balances_at(db, [account], as_of)[account.id]


def month_end_balances(
    db: Session, accounts: Sequence[Account], first_month: int, last_month: int
) -> dict[str, list[int]]:
    """`account_id` → its balance at each month end from ``first_month`` to ``last_month``.

    Months are `app.core.months` indexes, both ends included; each list holds one balance per
    month, oldest first, and is empty when the range is. Every point follows the `balances_at`
    rule. Snapshots are month-end figures (imports write one for each month a statement
    closes), so a month with one takes it; any other month carries the one before forward with
    its own rows added. Four queries whatever the number of accounts or months.
    """
    if not accounts:
        return {}
    if last_month < first_month:
        return {account.id: [] for account in accounts}
    ids = [account.id for account in accounts]
    start, end = first_of_month(first_month), last_of_month(last_month)
    carried = balances_at(db, accounts, last_of_month(first_month - 1))

    snapshots: dict[tuple[str, int], int] = {}
    for account_id, period_end, balance in db.execute(
        select(
            AccountBalanceSnapshot.account_id,
            AccountBalanceSnapshot.period_end,
            AccountBalanceSnapshot.balance_minor,
        )
        .where(
            AccountBalanceSnapshot.account_id.in_(ids),
            AccountBalanceSnapshot.period_end >= start,
            AccountBalanceSnapshot.period_end <= end,
        )
        .order_by(AccountBalanceSnapshot.period_end)
    ).tuples():
        snapshots[account_id, month_index(period_end)] = balance

    year, month = month_bucket()
    row_sums: dict[tuple[str, int], int] = {}
    for account_id, y, m, total in db.execute(
        select(Transaction.account_id, year, month, func.sum(Transaction.amount_minor))
        .where(
            Transaction.account_id.in_(ids),
            Transaction.booked_date >= start,
            Transaction.booked_date <= end,
        )
        .group_by(Transaction.account_id, year, month)
    ).tuples():
        row_sums[account_id, month_index(date(*bucket_key(y, m), 1))] = int(total)

    series: dict[str, list[int]] = {}
    for account in accounts:
        balance = carried[account.id]
        points: list[int] = []
        for index in range(first_month, last_month + 1):
            snapshot = snapshots.get((account.id, index))
            if snapshot is not None:
                balance = snapshot
            else:
                balance += row_sums.get((account.id, index), 0)
            points.append(balance)
        series[account.id] = points
    return series


def net_flows(db: Session, accounts: Sequence[Account], after: date) -> dict[str, int]:
    """`account_id` → the sum of its rows booked after ``after``; accounts with none are absent."""
    if not accounts:
        return {}
    rows = db.execute(
        select(Transaction.account_id, func.sum(Transaction.amount_minor))
        .where(
            Transaction.account_id.in_([account.id for account in accounts]),
            Transaction.booked_date > after,
        )
        .group_by(Transaction.account_id)
    ).tuples()
    return {account_id: int(total) for account_id, total in rows}


def shift_opening_balance(db: Session, account: Account, new_opening_balance_minor: int) -> None:
    """Change the account's opening balance, keeping the cache and every snapshot consistent.

    The ledger itself is untouched by this, so every figure derived from the opening
    balance — the cache and each monthly snapshot — must move by exactly the delta the
    opening balance moves by, rather than being recomputed independently of it. A cache-only
    fix (or none at all) would leave existing snapshots silently wrong: still offset by the
    old opening balance, so `balances_at` would answer differently before and after a snapshot
    boundary for a balance that never actually changed on the given date.

    Used both when an import derives the opening balance from a statement's first `LEDGERBAL`
    and when a user corrects it by hand — the two are the same operation with a different
    source for the new value.
    """
    delta = new_opening_balance_minor - account.opening_balance_minor
    if delta == 0:
        return
    account.opening_balance_minor = new_opening_balance_minor
    account.cached_balance_minor += delta
    db.execute(
        update(AccountBalanceSnapshot)
        .where(AccountBalanceSnapshot.account_id == account.id)
        .values(balance_minor=AccountBalanceSnapshot.balance_minor + delta)
    )
