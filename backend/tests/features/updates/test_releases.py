"""Tests for reading the newest release from GitHub and for version ordering."""

import asyncio
from collections.abc import Callable, Coroutine
from typing import Any

import httpx

from app.features.updates.releases import (
    LATEST_RELEASE_URL,
    GitHubReleases,
)


def run[T](coro: Coroutine[Any, Any, T]) -> T:
    """Drive one coroutine to completion (avoids depending on an async pytest plugin)."""
    return asyncio.run(coro)


def _releases(
    handler: Callable[[httpx.Request], httpx.Response],
) -> tuple[GitHubReleases, list[httpx.Request]]:
    seen: list[httpx.Request] = []

    def record(request: httpx.Request) -> httpx.Response:
        seen.append(request)
        return handler(request)

    return GitHubReleases(transport=httpx.MockTransport(record)), seen


def test_the_request_carries_nothing_about_the_user() -> None:
    releases, seen = _releases(lambda _: httpx.Response(200, json={"tag_name": "v0.2.0"}))

    run(releases.latest_version())

    (request,) = seen
    assert request.method == "GET"
    assert str(request.url) == LATEST_RELEASE_URL
    assert request.url.query == b""
    # No version in the user agent, no cookies, no auth.
    assert request.headers["user-agent"] == "Bastide"
    assert "cookie" not in request.headers
    assert "authorization" not in request.headers
