"""The rule pack wire format: what a pack may contain, and what it may not."""

from typing import Any

import pytest
from fastapi.testclient import TestClient

from tests.features.rules.packs.helpers import entry, pack, preview
from tests.features.rules.test_rules import _register


def _without_version() -> dict[str, Any]:
    payload = pack(entry("CARREFOUR"))
    del payload["format_version"]
    return payload


def test_a_valid_pack_with_every_permitted_match_type_and_metadata_parses(
    client: TestClient,
) -> None:
    headers, _ = _register(client)
    payload = pack(
        entry("CARREFOUR", type_="contains", enabled=False, comment="Pour les tests"),
        entry("SNCF", type_="equals"),
        entry("100000:", field="amount", type_="range"),
        entry("X" * 255),
        description="Un pack de test.",
        source_url="https://example.com/pack.json",
    )

    status_code, body = preview(client, headers, pack=payload)

    assert status_code == 200
    assert (body["name"], body["total"]) == ("Test pack", 4)


@pytest.mark.parametrize(
    ("body", "message"),
    [
        ({"pack": pack(entry("CARREFOUR"), format_version=0)}, "format_version 1"),
        (
            {"pack": pack(entry("CARREFOUR"), format_version=2)},
            "Unsupported rule pack format_version 2",
        ),
        ({"pack": _without_version()}, None),
        ({"pack": pack(entry(r"CARREFOUR \d{4}", type_="regex"))}, "not allowed in a rule pack"),
        ({"pack": pack(entry("X" * 256))}, None),
        ({"pack": pack(*[entry(f"MARCHAND {index}") for index in range(1001)])}, None),
        ({"pack": pack(entry("CARREFOUR", priority=1))}, None),
        ({"pack": pack(entry("CARREFOUR", "Courses"))}, None),
        ({}, None),
        ({"pack": pack(entry("CARREFOUR")), "builtin_id": "fr-common.v1"}, None),
    ],
)
def test_a_malformed_pack_or_request_is_refused(
    client: TestClient, body: dict[str, Any], message: str | None
) -> None:
    headers, _ = _register(client)

    status_code, response = preview(client, headers, **body)

    assert status_code == 422
    if message is not None:
        assert message in str(response)


def test_an_unknown_builtin_pack_is_a_404(client: TestClient) -> None:
    headers, _ = _register(client)

    status_code, body = preview(client, headers, builtin_id="nope.v9")

    assert (status_code, body["error"]["code"]) == (404, "RULE_PACK_NOT_FOUND")
