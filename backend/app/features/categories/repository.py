"""Data access for `Category` rows. The only place that queries this table."""

from collections.abc import Sequence

from sqlalchemy import delete, select, update
from sqlalchemy.orm import Session

from app.features.categories.models import Category
from app.features.recurring.models import RecurringSeries
from app.features.rules.models import CategorizationRule
from app.features.transactions.models import Transaction


class CategoryRepository:
    """Queries and writes for categories: system rows plus a user's own."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def list_for_user(self, user_id: str) -> list[Category]:
        """System categories plus this user's own, system groups first."""
        return list(
            self._db.scalars(
                select(Category)
                .where((Category.user_id == user_id) | (Category.user_id.is_(None)))
                .order_by(Category.is_system.desc(), Category.name)
            )
        )

    def get_owned_by_id_for_user(self, category_id: str, user_id: str) -> Category | None:
        """Fetch a category the user owns (never a system row — those have `user_id=None`)."""
        return self._db.scalar(
            select(Category).where(Category.id == category_id, Category.user_id == user_id)
        )

    def get_visible_by_id_for_user(self, category_id: str, user_id: str) -> Category | None:
        """Fetch a category the user may *target*: their own, or a shared system row.

        Wider than `get_owned_by_id_for_user` on purpose: a system category is a perfectly
        good destination for a rule or a correction, it just can't be edited or deleted.
        """
        return self._db.scalar(
            select(Category).where(
                Category.id == category_id,
                (Category.user_id == user_id) | (Category.user_id.is_(None)),
            )
        )

    def list_system_by_names_for_user(self, names: Sequence[str], user_id: str) -> list[Category]:
        """Fetch the *system* categories whose i18n key is in ``names``, in one query.

        What a rule pack's `category_key` resolves against. Restricted to system rows because a
        pack references categories by the key `seed.py` stores in `name`, and only system rows
        carry one — a user-defined category's `name` is free text that happens to live in the
        same column. The user clause is then belt and braces: it makes it structurally impossible
        for a shared file to bind a row belonging to somebody else.
        """
        if not names:
            return []
        return list(
            self._db.scalars(
                select(Category).where(
                    Category.name.in_(names),
                    Category.is_system.is_(True),
                    (Category.user_id == user_id) | (Category.user_id.is_(None)),
                )
            )
        )

    def add(self, category: Category) -> Category:
        self._db.add(category)
        self._db.commit()
        self._db.refresh(category)
        return category

    def update(self, category: Category) -> Category:
        self._db.commit()
        self._db.refresh(category)
        return category

    def subtree_ids(self, category: Category) -> list[str]:
        """The ids of ``category`` and every subcategory under it, parents before children."""
        ids = [category.id]
        frontier = ids
        while frontier:
            frontier = list(
                self._db.scalars(
                    select(Category.id).where(
                        Category.parent_id.in_(frontier), Category.user_id == category.user_id
                    )
                )
            )
            ids += frontier
        return ids

    def delete_subtree(self, ids: list[str], replacement_id: str | None) -> None:
        """Delete the categories ``ids`` (from `subtree_ids`), in one DB transaction.

        What points at them goes first, or the foreign keys refuse the delete. With a
        ``replacement_id``, their transactions, rules and recurring series move to it as they
        are: a merge keeps every categorisation. Without one, their transactions go back to the
        review queue uncategorised, the rules that file into them are deleted (a rule with no
        category can't run), and recurring series just lose their category.
        """
        if replacement_id is not None:
            for model in (Transaction, CategorizationRule, RecurringSeries):
                self._db.execute(
                    update(model)
                    .where(model.category_id.in_(ids))
                    .values(category_id=replacement_id)
                )
        else:
            # The bulk form of `transactions.filing.unfile`: keep the two in step.
            self._db.execute(
                update(Transaction)
                .where(Transaction.category_id.in_(ids))
                .values(
                    category_id=None,
                    categorization_source="uncategorized",
                    rule_id=None,
                    categorization_confidence=None,
                    needs_review=True,
                )
            )
            self._db.execute(
                update(RecurringSeries)
                .where(RecurringSeries.category_id.in_(ids))
                .values(category_id=None)
            )
            # Their logos go with them (`ON DELETE CASCADE`).
            self._db.execute(
                delete(CategorizationRule).where(CategorizationRule.category_id.in_(ids))
            )
        # Deepest first, so no row is deleted while a child still points at it.
        for category_id in reversed(ids):
            self._db.execute(delete(Category).where(Category.id == category_id))
        self._db.commit()
