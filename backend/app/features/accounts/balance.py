"""The account balance rule, implemented once: the current balance, a date's, a month-end series.

A balance at any date is the last one a statement declared at or before it (a snapshot), or the
opening balance when there is none, plus the rows booked since. `Account.cached_balance_minor`
holds the current one so normal reads are O(1). The account detail curve and the net-worth series
read it from here, so they cannot disagree. See the database skill for the full balance strategy.
"""

from collections import defaultdict
from collections.abc import Sequence
from datetime import date

from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.core.months import first_of_month, last_of_month
from app.features.accounts.models import Account, AccountBalanceSnapshot
from app.features.transactions.models import Transaction


def current_balance(account: Account) -> int:
    """The account's current balance, read straight from the cache. O(1) — no query."""
    return account.cached_balance_minor


def current_balances(accounts: Sequence[Account]) -> dict[str, int]:
    """`account_id` → its current balance, for every account given; see `current_balance`.

    Read from the cache like `current_balance`, so no query whatever the number of accounts.
    """
    return {account.id: current_balance(account) for account in accounts}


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
    rule, applied day by day since a statement may declare its balance on any day. Four queries
    whatever the number of accounts or months.
    """
    if not accounts:
        return {}
    if last_month < first_month:
        return {account.id: [] for account in accounts}
    ids = [account.id for account in accounts]
    start, end = first_of_month(first_month), last_of_month(last_month)
    carried = balances_at(db, accounts, last_of_month(first_month - 1))

    snapshots: dict[str, dict[date, int]] = defaultdict(dict)
    for account_id, day, balance in db.execute(
        select(
            AccountBalanceSnapshot.account_id,
            AccountBalanceSnapshot.period_end,
            AccountBalanceSnapshot.balance_minor,
        ).where(
            AccountBalanceSnapshot.account_id.in_(ids),
            AccountBalanceSnapshot.period_end >= start,
            AccountBalanceSnapshot.period_end <= end,
        )
    ).tuples():
        snapshots[account_id][day] = balance

    flows: dict[str, dict[date, int]] = defaultdict(dict)
    for account_id, day, total in db.execute(
        select(Transaction.account_id, Transaction.booked_date, func.sum(Transaction.amount_minor))
        .where(
            Transaction.account_id.in_(ids),
            Transaction.booked_date >= start,
            Transaction.booked_date <= end,
        )
        .group_by(Transaction.account_id, Transaction.booked_date)
    ).tuples():
        flows[account_id][day] = int(total)

    series: dict[str, list[int]] = {}
    for account in accounts:
        balance = carried[account.id]
        declared, moved = snapshots[account.id], flows[account.id]
        days = sorted(declared.keys() | moved.keys(), reverse=True)
        points: list[int] = []
        for month in range(first_month, last_month + 1):
            while days and days[-1] <= last_of_month(month):
                day = days.pop()
                # A declared balance already holds its own day's rows.
                balance = declared[day] if day in declared else balance + moved[day]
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
