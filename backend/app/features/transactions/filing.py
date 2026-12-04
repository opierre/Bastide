"""How a transaction gets filed: the one writer of its categorisation state.

A row's categorisation state is five fields that only make sense together: `category_id`,
`categorization_source`, `rule_id`, `categorization_confidence` and `needs_review`. Each
transition below sets all five, so no caller can leave one stale (a model's confidence on a row
the user corrected, a rule id on a row the model filed).

Invariants this module owns:

- **The user wins.** `file_by_rule` and `file_by_model` leave a row the user filed untouched;
  only `file_by_user` and `unfile` write over it.
- **A user's category must be one they may see** (`file_by_user` checks it).
- `rule_id` is set only while a rule filed the row, `categorization_confidence` only while the
  model did.

Nothing here commits: the caller owns the DB transaction.
"""

from app.features.categories.repository import CategoryRepository
from app.features.categories.service import require_assignable
from app.features.rules.models import CategorizationRule
from app.features.transactions.models import Transaction


def file_by_rule(transaction: Transaction, rule: CategorizationRule) -> bool:
    """File ``transaction`` under ``rule``'s category, unless the user filed it.

    Returns:
        Whether the row's category or review state changed. A row only re-attributed to
        another rule with the same category records the new rule but returns ``False``.
    """
    if transaction.categorization_source == "user":
        return False
    changed = not (
        transaction.category_id == rule.category_id
        and transaction.categorization_source == "rule"
        and transaction.needs_review is False
    )
    _set(transaction, rule.category_id, "rule", rule_id=rule.id)
    return changed


def file_by_model(transaction: Transaction, category_id: str, confidence: float) -> bool:
    """File ``transaction`` under the model's ``category_id``, unless the user filed it.

    Returns:
        Whether the row was filed (``False`` for a row the user filed).
    """
    if transaction.categorization_source == "user":
        return False
    _set(transaction, category_id, "model", confidence=confidence)
    return True


def file_by_user(
    transaction: Transaction, category_id: str, *, user_id: str, categories: CategoryRepository
) -> None:
    """File ``transaction`` under the category the user picked, which no rule or model run
    will then override.

    Raises:
        CategoryInvalidError: no such category, or it is another user's.
    """
    require_assignable(categories, user_id, category_id)
    _set(transaction, category_id, "user")


def unfile(transaction: Transaction) -> None:
    """Send ``transaction`` back to the review queue, uncategorised. Also the state a new row
    starts in."""
    transaction.category_id = None
    transaction.categorization_source = "uncategorized"
    transaction.rule_id = None
    transaction.categorization_confidence = None
    transaction.needs_review = True


def _set(
    transaction: Transaction,
    category_id: str,
    source: str,
    *,
    rule_id: str | None = None,
    confidence: float | None = None,
) -> None:
    transaction.category_id = category_id
    transaction.categorization_source = source
    transaction.rule_id = rule_id
    transaction.categorization_confidence = confidence
    transaction.needs_review = False
