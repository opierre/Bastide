"""Tests for exporting rule logos in a pack: the flag, the round trip, and the per-pack cap."""

import base64

import pytest
from fastapi.testclient import TestClient

from app.features.rules.packs import service as service_module
from tests.features.rules.packs.helpers import (
    TRANSIT,
    entry,
    export_pack,
    import_pack,
    pack,
)
from tests.features.rules.packs.test_logos import _embedded, _logo, _picture, _rules
from tests.features.rules.test_rules import _register


def _with_logos(client: TestClient, headers: dict[str, str]) -> None:
    """Two rules with a logo and one without, through an ordinary import."""
    status_code, body = import_pack(
        client,
        headers,
        pack=pack(
            entry("EPICERIE LUNE", logo=_embedded(_picture(colour=(10, 120, 60)))),
            entry("VELO RAPIDE", TRANSIT, logo=_embedded(_picture("JPEG", (30, 30, 200)))),
            entry("BOULANGERIE DU PORT"),
        ),
    )
    assert status_code == 200
    assert body["logo_count"] == 2


def test_an_exported_logo_is_the_stored_png_only_when_asked_for(client: TestClient) -> None:
    headers, _ = _register(client)
    _with_logos(client, headers)
    rules = _rules(client, headers)

    plain = export_pack(client, headers)
    assert all("logo" not in rule for rule in plain["pack"]["rules"])
    assert (plain["logo_count"], plain["logo_bytes"], plain["logos_too_large"]) == (0, 0, False)

    body = export_pack(client, headers, include_logos=True)

    exported = {rule["pattern"]: rule.get("logo") for rule in body["pack"]["rules"]}
    stored = {
        pattern: _logo(client, headers, rules[pattern]["id"])
        for pattern in ("EPICERIE LUNE", "VELO RAPIDE")
    }
    assert exported["BOULANGERIE DU PORT"] is None
    for pattern, image in stored.items():
        assert image is not None
        assert base64.b64decode(exported[pattern]["data"], validate=True) == image
    assert body["logo_count"] == 2
    assert body["logo_bytes"] == sum(len(image) for image in stored.values() if image)
    assert body["logos_too_large"] is False
    # The pack schema admits no null: unset optional fields are left out instead.
    assert None not in body["pack"].values()
    assert all(None not in rule.values() for rule in body["pack"]["rules"])


def test_logos_round_trip_to_a_fresh_profile(client: TestClient) -> None:
    author, _ = _register(client)
    _with_logos(client, author)
    exported = export_pack(client, author, include_logos=True)["pack"]

    friend, _ = _register(client, "basile@example.com")
    status_code, body = import_pack(client, friend, pack=exported)

    assert status_code == 200
    assert (body["created_count"], body["logo_count"], body["logo_failures"]) == (3, 2, [])
    theirs, ours = _rules(client, author), _rules(client, friend)
    for pattern in ("EPICERIE LUNE", "VELO RAPIDE"):
        original = _logo(client, author, theirs[pattern]["id"])
        assert original is not None
        assert _logo(client, friend, ours[pattern]["id"]) == original
    assert ours["BOULANGERIE DU PORT"]["logo_updated_at"] is None


def test_logos_over_the_per_pack_cap_are_all_left_out_and_reported(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    headers, _ = _register(client)
    _with_logos(client, headers)
    monkeypatch.setattr(service_module, "MAX_PACK_LOGO_BYTES", 100)

    body = export_pack(client, headers, include_logos=True)

    assert body["logos_too_large"] is True
    assert body["logo_count"] == 0
    assert body["logo_bytes"] > 100
    assert len(body["pack"]["rules"]) == 3
    assert all("logo" not in rule for rule in body["pack"]["rules"])
    friend, _ = _register(client, "basile@example.com")
    status_code, _ = import_pack(client, friend, pack=body["pack"])
    assert status_code == 200
