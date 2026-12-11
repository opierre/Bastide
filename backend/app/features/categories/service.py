"""Business logic for category CRUD: system rows are read-only, users manage their own."""

from app.core.errors import NotFoundError, ValidationError
from app.features.categories.models import Category
from app.features.categories.repository import CategoryRepository
from app.features.categories.schemas import CategoryCreate, CategoryUpdate


class CategoryNotFoundError(NotFoundError):
    """Raised when a category doesn't exist, isn't the caller's, or is a system category."""

    code = "CATEGORY_NOT_FOUND"


class CategoryInvalidError(ValidationError):
    """Raised when a payload's ``category_id`` is not one the caller may assign.

    Distinct from `CategoryNotFoundError`: that one answers a request *for* a category
    (`GET/PATCH/DELETE /categories/{id}`), where a bad id means the addressed resource does not
    exist. Here the category is a *field* of some other resource — a rule, a transaction
    override, a subscription — so an id the caller cannot see is a bad field value rather than a
    missing endpoint, which is why it is a 422 carrying the offending field in `details`.
    """

    code = "CATEGORY_INVALID"


class CategoryReplacementInvalidError(ValidationError):
    """Raised when a delete's ``replacement_id`` is not a category the transactions can move to:
    one the caller may not assign, or the deleted category itself or one of its subcategories."""

    code = "CATEGORY_REPLACEMENT_INVALID"


def require_assignable(categories: CategoryRepository, user_id: str, category_id: str) -> Category:
    """The category ``category_id`` names, if the caller may put it on one of their rows.

    The one check behind every `category_id` field (a transaction, a rule, a series). The
    foreign key only proves the row exists: it knows nothing about users, so without this a row
    could carry another user's private category and render its label and colour here.

    Raises:
        CategoryInvalidError: no such category, or it is another user's.
    """
    category = categories.get_visible_by_id_for_user(category_id, user_id)
    if category is None:
        raise CategoryInvalidError(
            "Category not found.", {"field": "category_id", "category_id": category_id}
        )
    return category


class CategoryService:
    """Category listing (system + user) and CRUD scoped to the user's own rows."""

    def __init__(self, repository: CategoryRepository) -> None:
        self._repository = repository

    def list_for_user(self, user_id: str) -> list[Category]:
        """List system categories plus this user's own."""
        return self._repository.list_for_user(user_id)

    def get_own(self, user_id: str, category_id: str) -> Category:
        """Fetch a category the user owns.

        Raises:
            CategoryNotFoundError: no such category, it belongs to another user, or it's a
                system category (system rows have `user_id=None` and are never user-owned).
        """
        category = self._repository.get_owned_by_id_for_user(category_id, user_id)
        if category is None:
            raise CategoryNotFoundError("Category not found.")
        return category

    def create(self, user_id: str, data: CategoryCreate) -> Category:
        """Create a new user category."""
        category = Category(
            user_id=user_id,
            parent_id=data.parent_id,
            name=data.name,
            kind=data.kind,
            icon=data.icon,
            color=data.color,
            is_system=False,
        )
        return self._repository.add(category)

    def update(self, user_id: str, category_id: str, data: CategoryUpdate) -> Category:
        """Patch mutable fields on a user's own category.

        Raises:
            CategoryNotFoundError: no such category, it belongs to another user, or it's system.
        """
        category = self.get_own(user_id, category_id)
        if data.name is not None:
            category.name = data.name
        if data.kind is not None:
            category.kind = data.kind
        if data.parent_id is not None:
            category.parent_id = data.parent_id
        if data.icon is not None:
            category.icon = data.icon
        if data.color is not None:
            category.color = data.color
        return self._repository.update(category)

    def delete(self, user_id: str, category_id: str, replacement_id: str | None = None) -> None:
        """Delete a user's own category with its subcategories.

        With a ``replacement_id``, their transactions, rules and recurring series move to that
        category. Without one, the rules that file into them are deleted and their transactions
        go back to uncategorised.

        Raises:
            CategoryNotFoundError: no such category, it belongs to another user, or it's system.
            CategoryReplacementInvalidError: the replacement is not assignable, or is being
                deleted.
        """
        category = self.get_own(user_id, category_id)
        ids = self._repository.subtree_ids(category)
        if replacement_id is not None:
            details = {"field": "replacement_id", "replacement_id": replacement_id}
            try:
                require_assignable(self._repository, user_id, replacement_id)
            except CategoryInvalidError:
                raise CategoryReplacementInvalidError("Category not found.", details) from None
            if replacement_id in ids:
                raise CategoryReplacementInvalidError("The replacement is being deleted.", details)
        self._repository.delete_subtree(ids, replacement_id)
