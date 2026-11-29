"""Tests for the `bastide-backend` command line."""


import pytest

from app import cli


@pytest.mark.parametrize("host", ["0.0.0.0", "192.168.1.10", "example.com"])
def test_refuses_to_bind_beyond_loopback(host: str) -> None:
    with pytest.raises(SystemExit):
        cli.parse_args(["--host", host])
