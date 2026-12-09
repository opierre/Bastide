"""Data access for goals, their allocations and banner images. The only place querying them."""

from collections.abc import Sequence
from datetime import date

from sqlalchemy import Select, delete, func, select
from sqlalchemy.orm import Session, undefer

from app.features.goals.models import Goal, GoalAllocation, GoalImage

#: `sum()` over no rows is NULL, and a goal with no allocations has progress 0, not "unknown".
_PROGRESS = func.coalesce(func.sum(GoalAllocation.amount_minor), 0)


class GoalRepository:
    """Queries and writes for goals and their allocations, always scoped to a user."""

    def __init__(self, db: Session) -> None:
        self._db = db

    def list_for_user(self, user_id: str, statuses: Sequence[str]) -> list[tuple[Goal, int]]:
        """The user's goals in the given statuses, each with its progress, oldest first.

        Progress arrives as one grouped aggregate rather than a ledger load per goal:
        the panel shows every goal at once, so summing in Python would
        mean reading the whole allocation history to render four progress bars.
        """
        rows = self._db.execute(
            self._with_progress(select(Goal))
            .where(Goal.user_id == user_id, Goal.status.in_(statuses))
            .order_by(Goal.created_at)
        )
        return [(goal, int(progress)) for goal, progress in rows]

    def get_for_user(self, goal_id: str, user_id: str) -> tuple[Goal, int] | None:
        """One goal the user owns with its progress, or `None` — including another user's."""
        row = self._db.execute(
            self._with_progress(select(Goal)).where(Goal.id == goal_id, Goal.user_id == user_id)
        ).first()
        if row is None:
            return None
        goal, progress = row
        return goal, int(progress)

    def progress_for(self, goal_id: str) -> int:
        """The signed sum of a goal's allocations, computed by the database."""
        return int(self._db.scalar(select(_PROGRESS).where(GoalAllocation.goal_id == goal_id)) or 0)

    def add(self, goal: Goal) -> Goal:
        self._db.add(goal)
        self._db.commit()
        self._db.refresh(goal)
        return goal

    def save(self, goal: Goal) -> Goal:
        self._db.commit()
        self._db.refresh(goal)
        return goal

    def delete_goal(self, goal: Goal) -> None:
        """Delete a goal; its allocations and banner image go with it.

        The allocations are removed explicitly rather than left to the foreign key's cascade,
        so the delete does not depend on the connection having foreign keys switched on.
        """
        self._db.execute(delete(GoalAllocation).where(GoalAllocation.goal_id == goal.id))
        self._db.delete(goal)
        self._db.commit()

    def get_image(self, goal: Goal) -> GoalImage | None:
        """The goal's banner with its bytes, which listing goals leaves unloaded."""
        return self._db.scalar(
            select(GoalImage).where(GoalImage.goal_id == goal.id).options(undefer(GoalImage.image))
        )

    def save_image(self, goal: Goal, image: GoalImage) -> Goal:
        """Give the goal this banner, replacing any earlier one."""
        if goal.image is None:
            goal.image = image
        else:
            goal.image.image = image.image
            goal.image.content_type = image.content_type
            goal.image.updated_at = image.updated_at
        return self.save(goal)

    def delete_image(self, goal: Goal) -> Goal:
        goal.image = None
        return self.save(goal)

    def ledgers(self, goal_ids: Sequence[str]) -> dict[str, list[tuple[date, int]]]:
        """Each of these goals' allocations as `(allocated_on, amount_minor)`, oldest first."""
        rows = self._db.execute(
            select(GoalAllocation.goal_id, GoalAllocation.allocated_on, GoalAllocation.amount_minor)
            .where(GoalAllocation.goal_id.in_(goal_ids))
            .order_by(GoalAllocation.allocated_on, GoalAllocation.created_at)
        )
        ledgers: dict[str, list[tuple[date, int]]] = {}
        for goal_id, allocated_on, amount_minor in rows:
            ledgers.setdefault(goal_id, []).append((allocated_on, amount_minor))
        return ledgers

    def list_allocations(self, goal_id: str) -> list[GoalAllocation]:
        """A goal's allocations, newest first — the order the history table reads in."""
        return list(
            self._db.scalars(
                select(GoalAllocation)
                .where(GoalAllocation.goal_id == goal_id)
                .order_by(GoalAllocation.allocated_on.desc(), GoalAllocation.created_at.desc())
            )
        )

    def get_allocation(self, allocation_id: str, goal_id: str) -> GoalAllocation | None:
        """One allocation of this goal, or `None` — including one belonging to another goal."""
        return self._db.scalar(
            select(GoalAllocation).where(
                GoalAllocation.id == allocation_id, GoalAllocation.goal_id == goal_id
            )
        )

    # The two ledger writes only flush: the service commits them with the settled status.
    def add_allocation(self, allocation: GoalAllocation) -> GoalAllocation:
        self._db.add(allocation)
        self._db.flush()
        return allocation

    def delete_allocation(self, allocation: GoalAllocation) -> None:
        self._db.delete(allocation)
        self._db.flush()

    @staticmethod
    def _with_progress(query: Select[tuple[Goal]]) -> Select[tuple[Goal, int]]:
        """Attach the progress aggregate. Outer-joined: a goal with no allocations still exists."""
        return (
            query.add_columns(_PROGRESS)
            .outerjoin(GoalAllocation, GoalAllocation.goal_id == Goal.id)
            .group_by(Goal.id)
        )
