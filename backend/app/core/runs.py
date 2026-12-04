"""Background runs: how a run is launched, and how it always ends somewhere.

A run is work a request starts and returns from at once (a categorisation run, a rule pack
import). This module owns what every such run shares, so a feature keeps only two things: its
body, the work itself, and its record, where the run's state is kept.

- `launch` hands the run's coroutine to the event loop and holds the task until it ends.
  Routes get it through the `get_run_launcher` dependency, which tests override to run the
  coroutine when they choose.
- `run_guarded` opens the run's session, runs the body, and settles the run: on success the
  record turns the body's outcome into a terminal status, on any exception the record marks the
  run failed. Either way `finished_at` is stamped and the terminal event is published. It
  never raises, since there is no caller left to tell.

The record is a real seam: a categorisation run is a table row, a pack import run an
in-memory snapshot, and each feature brings the adapter for its own storage.

Runs execute as plain asyncio tasks rather than through a queue or broker: the sidecar is one
process serving one user, so a broker would add an operational dependency to buy concurrency
nobody has.
"""

import asyncio
import logging
from collections.abc import Awaitable, Callable, Coroutine
from dataclasses import dataclass, field
from datetime import UTC, datetime
from typing import Any, Protocol

from sqlalchemy.orm import Session

from app.core.db import SessionFactory
from app.core.progress import RunReporter

logger = logging.getLogger(__name__)

#: Hands a coroutine off to run detached from the request that created it. Injected so tests
#: can drive the run deterministically instead of racing the event loop.
type RunLauncher = Callable[[Coroutine[Any, Any, None]], None]

# Tasks are held here for as long as they run: asyncio keeps only a weak reference to a task,
# so one that nothing else holds can be garbage-collected mid-run.
_background_tasks: set[asyncio.Task[None]] = set()


def launch(coro: Coroutine[Any, Any, None]) -> None:
    """Schedule ``coro`` on the running loop and return at once.

    Requires a running event loop, which is what an `async def` route body gives it: the
    response goes out on the current task while the run continues on the new one.
    """
    task = asyncio.create_task(coro)
    _background_tasks.add(task)
    task.add_done_callback(_background_tasks.discard)


def get_run_launcher() -> RunLauncher:
    """The launcher dependency; overridden in tests to make execution deterministic."""
    return launch


@dataclass(frozen=True)
class Terminal:
    """The terminal event a settled run publishes."""

    done: int
    total: int
    counts: dict[str, int] = field(default_factory=dict)
    #: Set when the run failed: what went wrong, user-safe. Unset means it finished.
    error_message: str | None = None


class RunRecord[T](Protocol):
    """Where a run's state is kept, and how it settles on a terminal status.

    ``T`` is what the feature's body returns when it completes.
    """

    def settle(self, db: Session, outcome: T, finished_at: datetime) -> Terminal | None:
        """Record the terminal status ``outcome`` stands for, on the run's own session.

        Returns the event to publish, or None when the run is already terminal (cancelled,
        for instance) and has published its own event.
        """
        ...

    def fail(self, error: Exception, finished_at: datetime) -> Terminal | None:
        """Mark the run failed after ``error``, without the session it died on.

        Returns the event to publish, or None when the run had already ended.
        """
        ...


async def run_guarded[T](
    session_factory: SessionFactory,
    reporter: RunReporter,
    record: RunRecord[T],
    body: Callable[[Session], Awaitable[T | None]],
    *,
    clock: Callable[[], datetime] = lambda: datetime.now(UTC),
) -> None:
    """Run ``body`` on a session of its own and settle the run, whatever happens.

    ``body`` returns its outcome, or None when the run turned out not to be its to execute
    (already picked up, say): then nothing is settled or published. Never raises.
    """
    db = session_factory()
    try:
        outcome = await body(db)
        terminal = None if outcome is None else record.settle(db, outcome, clock())
    except Exception as exc:  # noqa: BLE001 — the last frame before the task is discarded.
        logger.exception("Background run %s failed unexpectedly.", reporter.run_id)
        terminal = _fail_quietly(record, exc, clock(), reporter.run_id)
    finally:
        db.close()

    if terminal is None:
        return
    if terminal.error_message is not None:
        reporter.failed(
            terminal.done, terminal.total, terminal.error_message, counts=terminal.counts
        )
    else:
        reporter.finished(terminal.done, terminal.total, counts=terminal.counts)


def _fail_quietly[T](
    record: RunRecord[T], error: Exception, finished_at: datetime, run_id: str
) -> Terminal | None:
    """Record the failure; if even that fails, there is nothing further to try.

    A persisted run left in flight is caught by its feature's startup reconciliation.
    """
    try:
        return record.fail(error, finished_at)
    except Exception:
        logger.exception("Could not record the failure of background run %s.", run_id)
        return None
