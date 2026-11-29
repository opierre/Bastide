"""Every route refuses an anonymous request, except the few a signed-out user needs."""

import re

import pytest
from fastapi import FastAPI
from fastapi.routing import APIWebSocketRoute, iter_route_contexts
from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

from app.core.websocket import CLOSE_UNAUTHENTICATED

# A signed-out user registers, logs in, checks a name or recovers a password; the shell polls
# health before anyone signs in.
PUBLIC = {
    ("GET", "/api/v1/health"),
    ("POST", "/api/v1/auth/register"),
    ("POST", "/api/v1/auth/login"),
    ("POST", "/api/v1/auth/availability"),
    ("POST", "/api/v1/auth/password-reset"),
}
_PARAM = re.compile(r"\{[^}]+\}")
_ANY_ID = "00000000-0000-0000-0000-000000000000"


def _routes(app: FastAPI) -> list[tuple[str, str]]:
    return sorted(
        (method.upper(), path)
        for path, operations in app.openapi()["paths"].items()
        for method in operations
    )


def _websockets(app: FastAPI) -> list[str]:
    # Included routers stay nested in `app.routes`; walking the contexts flattens them.
    return [
        route.path
        for context in iter_route_contexts(app.routes)
        if isinstance(route := context.original_route, APIWebSocketRoute)
    ]


def test_every_private_route_refuses_an_anonymous_request(app: FastAPI, client: TestClient) -> None:
    routes = _routes(app)
    assert len(routes) > 100
    open_routes = []
    for method, path in routes:
        if (method, path) in PUBLIC or not path.startswith("/api/"):
            continue
        response = client.request(method, _PARAM.sub(_ANY_ID, path))
        if response.status_code != 401:
            open_routes.append((method, path, response.status_code))

    assert open_routes == []


def test_every_websocket_refuses_an_anonymous_connection(app: FastAPI, client: TestClient) -> None:
    paths = _websockets(app)
    assert paths
    for path in paths:
        with (
            client.websocket_connect(_PARAM.sub(_ANY_ID, path)) as socket,
            pytest.raises(WebSocketDisconnect) as closed,
        ):
            socket.receive_text()
        assert closed.value.code == CLOSE_UNAUTHENTICATED, path
