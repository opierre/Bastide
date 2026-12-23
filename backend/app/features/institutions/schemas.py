"""Pydantic schemas for institutions."""

from datetime import datetime
from typing import Annotated

from pydantic import Base64Bytes, BaseModel, Field, StringConstraints

from app.core.images import MAX_UPLOAD_BYTES

InstitutionName = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=255)
]


class InstitutionRead(BaseModel):
    """An institution named by at least one of the user's accounts, placements or loans."""

    name: str
    names: list[str] = Field(description="Every spelling in use, `name` included.")
    account_count: int
    placement_count: int
    loan_count: int
    logo_id: str | None
    logo_updated_at: datetime | None


class InstitutionUpdate(BaseModel):
    """`PATCH /institutions`: the new name and, when sent, the new logo, saved together."""

    institution: str = Field(description="The institution to edit, by any of its spellings.")
    name: InstitutionName
    merge: bool = Field(
        default=False,
        description="Accept that `name` is another institution's: the two become one.",
    )
    logo: Base64Bytes | None = Field(
        default=None,
        # Base64 takes 4 characters for 3 bytes; the picture's own limit is checked decoded.
        max_length=MAX_UPLOAD_BYTES * 3 // 2,
        description="A PNG, JPEG or WebP picture in base64; null removes the logo, and leaving "
        "the field out keeps it.",
    )
