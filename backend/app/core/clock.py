"""The one clock every router reads "today" from."""

from datetime import date


def get_today() -> date:
    """The day figures are computed as of. A FastAPI dependency so tests can pin it."""
    return date.today()
