"""Deterministic, priority-ordered categorization rule matching. Pure — no DB access.

Internal to the rules feature: everything else goes through `ruleset.RuleSet`.
"""

import re
from collections.abc import Iterable
from datetime import date
from typing import NewType, Protocol

from app.features.rules.models import CategorizationRule


class RuleSubject(Protocol):
    """What a rule reads off a row: a `Transaction`, or anything shaped like one (its API
    representation, when the logo of a response is resolved)."""

    @property
    def booked_date(self) -> date: ...
    @property
    def amount_minor(self) -> int: ...
    @property
    def description_clean(self) -> str: ...
    @property
    def merchant(self) -> str | None: ...


PreparedRules = NewType("PreparedRules", tuple[CategorizationRule, ...])
"""Enabled rules in evaluation order, as `prepare` returns them."""


def prepare(rules: Iterable[CategorizationRule]) -> PreparedRules:
    """Keep the enabled rules, in the order the engine evaluates them: ascending priority.

    The one place that defines that order. Call it once per batch and hand the result to
    `match_rule` / `match_category` for every row, rather than ordering per row. The sort is
    stable, so rules sharing a priority keep the order they came in.
    """
    return PreparedRules(tuple(sorted((r for r in rules if r.enabled), key=lambda r: r.priority)))


def match_category(transaction: RuleSubject, rules: PreparedRules) -> str | None:
    """Return the `category_id` of the first prepared rule that matches.

    Returns None if no rule matches (the caller leaves the transaction uncategorized).
    """
    rule = match_rule(transaction, rules)
    return None if rule is None else rule.category_id


def match_rule(transaction: RuleSubject, rules: PreparedRules) -> CategorizationRule | None:
    """Return the first prepared rule that matches, or None."""
    for rule in rules:
        if matches(transaction, rule):
            return rule
    return None


def matches(transaction: RuleSubject, rule: CategorizationRule) -> bool:
    """True if ``rule`` holds for ``transaction``, ignoring priority and `enabled`.

    Its condition, on a transaction booked no earlier than the rule's `applies_from`.

    Public so the match preview can evaluate an unsaved rule through the very code that will
    later apply it: a `regex` or `range` condition has no `LIKE` equivalent, and a preview that
    disagreed with the rule it previews would be worse than none.
    """
    if rule.applies_from is not None and transaction.booked_date < rule.applies_from:
        return False
    return matches_condition(transaction, rule)


def matches_condition(transaction: RuleSubject, rule: CategorizationRule) -> bool:
    """True if ``rule``'s condition holds for ``transaction``, whatever its `applies_from`."""
    if rule.match_type == "range":
        return _matches_range(transaction.amount_minor, rule.pattern)

    value = _field_value(transaction, rule.match_field)
    if value is None:
        return False

    if rule.match_type == "contains":
        return rule.pattern.lower() in value.lower()
    if rule.match_type == "equals":
        return value.lower() == rule.pattern.lower()
    if rule.match_type == "regex":
        return re.search(rule.pattern, value) is not None
    return False


def _field_value(transaction: RuleSubject, match_field: str) -> str | None:
    if match_field == "description_clean":
        return transaction.description_clean
    if match_field == "merchant":
        return transaction.merchant
    if match_field == "amount":
        return str(transaction.amount_minor)
    return None


def _matches_range(amount_minor: int, pattern: str) -> bool:
    """Parse a `min:max` pattern; either side may be blank for an open-ended bound."""
    try:
        min_str, max_str = pattern.split(":", 1)
        minimum = int(min_str) if min_str else None
        maximum = int(max_str) if max_str else None
    except ValueError:
        return False
    if minimum is not None and amount_minor < minimum:
        return False
    return not (maximum is not None and amount_minor > maximum)
