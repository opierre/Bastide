"""A user's rules as one unit: what files a row, which rule filed it, which logo it shows.

The one module outside `engine.py` that knows how rules combine: enabled only, ascending
priority, first match wins, and a row the user filed is never refiled. Callers hand it rows
and never order, match or file rule by rule themselves.
"""

from collections.abc import Iterable
from functools import cached_property

from sqlalchemy import ColumnElement, and_, false, func, or_, true
from sqlalchemy.orm import Session

from app.features.rules.engine import PreparedRules, RuleSubject, match_rule, matches, prepare
from app.features.rules.models import CategorizationRule
from app.features.rules.repository import RuleRepository
from app.features.transactions.filing import file_by_rule
from app.features.transactions.models import Transaction

__all__ = ["RuleSet", "RuleSubject"]


class RuleSet:
    """Rules prepared once, in evaluation order, then run over any number of rows."""

    def __init__(self, rules: Iterable[CategorizationRule]) -> None:
        self._rules = prepare(rules)

    @classmethod
    def for_user(cls, db: Session, user_id: str) -> RuleSet:
        """The user's enabled rules."""
        return cls(RuleRepository(db).list_enabled_by_user(user_id))

    def file(self, transactions: Iterable[Transaction]) -> int:
        """File each row under the first rule that matches it, leaving rows the user filed
        and rows no rule matches as they are. Commits nothing.

        Returns:
            How many rows changed category or review state; a row only re-attributed to
            another rule with the same category is updated but not counted.
        """
        changed = 0
        for transaction in transactions:
            rule = match_rule(transaction, self._rules)
            if rule is not None and file_by_rule(transaction, rule):
                changed += 1
        return changed

    def sql_filter(self) -> ColumnElement[bool]:
        """A SQL condition every `Transaction` some rule matches meets, to narrow the rows
        loaded before `file` or `matching`. Never exact on its own: Python stays the final word.
        """
        return or_(false(), *(_prefilter(rule) for rule in self._rules))

    def matching[T: RuleSubject](self, rows: Iterable[T]) -> list[T]:
        """The rows any rule matches, in their order. Writes nothing: what a preview counts."""
        return [row for row in rows if match_rule(row, self._rules) is not None]

    def filing_rule(self, transaction: Transaction) -> CategorizationRule | None:
        """The rule that filed ``transaction``: the first that matches it and targets its
        category, and only for a row a rule filed."""
        if transaction.categorization_source != "rule" or transaction.category_id is None:
            return None
        for rule in self._rules:
            if rule.category_id == transaction.category_id and matches(transaction, rule):
                return rule
        return None

    def logo_rule(self, subject: RuleSubject) -> CategorizationRule | None:
        """The first rule with a logo that matches ``subject``."""
        return match_rule(subject, self._with_logo)

    @cached_property
    def _with_logo(self) -> PreparedRules:
        # Lazily, so a set that only files rows never reads its rules' logos.
        return prepare(rule for rule in self._rules if rule.logo is not None)


_TEXT_COLUMNS = {
    "description_clean": Transaction.description_clean,
    "merchant": Transaction.merchant,
}


def _prefilter(rule: CategorizationRule) -> ColumnElement[bool]:
    """A superset of the rows ``rule`` matches: its text test for `contains` / `equals`, its
    `applies_from` as a date bound; anything else (regex, range, amount) lets every row by."""
    column = _TEXT_COLUMNS.get(rule.match_field)
    condition: ColumnElement[bool] = true()
    if column is not None and rule.match_type in ("contains", "equals"):
        lowered, pattern = func.lower(column), rule.pattern.lower()
        text = (
            lowered.contains(pattern, autoescape=True)
            if rule.match_type == "contains"
            else lowered == pattern
        )
        # SQL lower() folds ASCII only (SQLite): a row with any non-ASCII character goes on
        # to the engine, whose str.lower() folds the rest.
        condition = or_(text, func.length(column) != func.octet_length(column))
    if rule.applies_from is not None:
        condition = and_(condition, Transaction.booked_date >= rule.applies_from)
    return condition
