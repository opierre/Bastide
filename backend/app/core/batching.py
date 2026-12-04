"""Splitting long lists for statements that bind one parameter per item.

SQLite caps the parameters of one statement, so an `IN (...)` over an unbounded id list, or an
insert of an unbounded row list, is sent in chunks instead. One constant sizes them all.
"""

from collections.abc import Iterator, Sequence

#: Items per statement: well under SQLite's bound-parameter cap.
SQLITE_PARAM_CHUNK = 500


def chunks[T](items: Sequence[T], size: int = SQLITE_PARAM_CHUNK) -> Iterator[Sequence[T]]:
    """Consecutive slices of ``items``, each at most ``size`` long; none for an empty input."""
    for start in range(0, len(items), size):
        yield items[start : start + size]
