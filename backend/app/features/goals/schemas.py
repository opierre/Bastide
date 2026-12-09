"""Pydantic I/O for savings goals and their allocation ledger."""

from datetime import date, datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator

from app.core.money import MAX_AMOUNT_MINOR

#: Every value `goals.status` may carry. `reached` is *derived* — it is settled from the
#: allocation sum, never asserted by a client (see `GoalStatusPatch`).
GoalStatus = Literal["active", "reached", "archived"]

#: The statuses a client may ask for. Archiving and restoring are the user's two decisions
#: about a goal; whether a restored goal lands on `active` or `reached` is
#: the backend's arithmetic, so `reached` is not something a payload may claim.
GoalStatusPatch = Literal["active", "archived"]

#: A goal's name, stripped before its length is checked, so a blank one is refused
#: rather than stored as an empty title.
GoalName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=255)]


class GoalCreate(BaseModel):
    """Payload creating a savings goal.

    `extra="forbid"` is what rejects an `account_id`: a goal is not linked to an account,
    and silently dropping the field would let a client believe it had
    stored something. `currency` is absent for the same reason it is absent from every other
    payload — it is the user's, not a per-row choice (multi-currency skill).
    """

    model_config = ConfigDict(extra="forbid")

    name: GoalName
    #: A target is an amount to reach, so positive — the money sign convention
    #: applies to movements, and a goal is not one.
    target_minor: int = Field(gt=0, le=MAX_AMOUNT_MINOR)
    target_date: date | None = None


class GoalUpdate(BaseModel):
    """Patch payload for a goal.

    Omitted fields are left alone. `target_date` is the one field with a cleared state: an
    explicit `null` removes the deadline, whereas `None` on the other fields means absent.
    """

    model_config = ConfigDict(extra="forbid")

    name: GoalName | None = None
    target_minor: int | None = Field(default=None, gt=0, le=MAX_AMOUNT_MINOR)
    target_date: date | None = None
    status: GoalStatusPatch | None = None


class GoalRead(BaseModel):
    """A goal as returned by the API, with its progress derived from the allocation ledger."""

    id: str
    name: str
    target_minor: int
    currency: str
    target_date: date | None
    status: GoalStatus
    #: The signed sum of the goal's allocations, so it falls again when money is taken back out.
    progress_minor: int
    #: `progress_minor / target_minor`, **unclamped**: an over-funded goal reports past 1.0 and
    #: the UI decides what to draw. A ratio, never a money value.
    progress_pct: float
    #: The date of the allocation that last carried progress to the target, or `None` while
    #: the goal is under it. The panel prints its month (« Atteint en avril 2026 »).
    reached_on: date | None
    #: When the banner image last changed, or `None` without one. The app fetches the picture
    #: from `GET /goals/{id}/image` and uses this to know when its copy is stale.
    image_updated_at: datetime | None
    created_at: datetime
    updated_at: datetime


class AllocationCreate(BaseModel):
    """Payload adding one line to a goal's ledger.

    `amount_minor` is signed: negative takes money back out of the envelope. There is no
    separate withdrawal endpoint, and no PATCH — a mistake is corrected with an offsetting
    line, which is what an honest ledger looks like.
    """

    model_config = ConfigDict(extra="forbid")

    amount_minor: int = Field(ge=-MAX_AMOUNT_MINOR, le=MAX_AMOUNT_MINOR)
    allocated_on: date
    note: str | None = Field(default=None, max_length=255)

    @field_validator("amount_minor")
    @classmethod
    def _not_zero(cls, value: int) -> int:
        # An allocation of nothing is a line that says nothing.
        if value == 0:
            raise ValueError("An allocation cannot be zero.")
        return value


class AllocationRead(BaseModel):
    """One allocation as returned by the API."""

    model_config = ConfigDict(from_attributes=True)

    id: str
    goal_id: str
    amount_minor: int = Field(ge=-MAX_AMOUNT_MINOR, le=MAX_AMOUNT_MINOR)
    allocated_on: date
    note: str | None
    created_at: datetime
