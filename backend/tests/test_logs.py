"""Tests for the sidecar's log destinations."""

import logging
from collections.abc import Generator

import pytest

from app.core import db


@pytest.fixture(autouse=True)
def _restore_root_logger() -> Generator[None]:
    root = logging.getLogger()
    handlers, level = root.handlers[:], root.level
    yield
    for handler in root.handlers[:]:
        root.removeHandler(handler)
        handler.close()
    for handler in handlers:
        root.addHandler(handler)
    root.setLevel(level)


def test_sql_errors_leave_parameter_values_out_of_their_message() -> None:
    assert db.engine.hide_parameters is True
