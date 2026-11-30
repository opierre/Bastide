"""The hue slots a category is drawn in (`docs/design/00-design-system.md` §2.4).

A category stores a slot, never a colour: the app's theme resolves the slot to a hue, so the
same category reads correctly in the dark and the light palettes. ``cat1``–``cat10`` and ``cat0``
are the slots a custom category may pick; ``income`` is Revenus, drawn in the theme's positive
colour, and is carried by its subcategories.
"""

from typing import Literal, get_args

CategoryHue = Literal[
    "cat0",
    "cat1",
    "cat2",
    "cat3",
    "cat4",
    "cat5",
    "cat6",
    "cat7",
    "cat8",
    "cat9",
    "cat10",
    "income",
]

#: Every slot, to check a value read from outside the API (a restored archive).
HUES: frozenset[str] = frozenset(get_args(CategoryHue))
