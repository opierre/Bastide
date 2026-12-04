"""Driving background runs by hand in API tests."""

import asyncio
from collections.abc import Coroutine
from typing import Any


class RunLauncherSpy:
    """Collects run coroutines instead of scheduling them.

    A real `asyncio.create_task` would leave every assertion racing the event loop; with the
    spy in place of the launcher, the test decides when, and how far, a run executes.
    """

    def __init__(self) -> None:
        self.pending: list[Coroutine[Any, Any, None]] = []

    def __call__(self, coro: Coroutine[Any, Any, None]) -> None:
        self.pending.append(coro)

    def drain(self) -> int:
        """Run every collected coroutine to completion; return how many there were."""
        count = 0
        while self.pending:
            asyncio.run(self.pending.pop(0))
            count += 1
        return count

    def discard(self) -> None:
        """Close collected coroutines without running them (silences 'never awaited')."""
        while self.pending:
            self.pending.pop(0).close()
