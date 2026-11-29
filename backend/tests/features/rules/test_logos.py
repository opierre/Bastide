"""Rule logos: upload round trip, which logo a transaction shows, backup and reset."""

import io
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.features.rules import logos as logos_module
from tests.api import register_user

# EXIF tags a phone photo carries: camera make and the GPS sub-IFD.
_MAKE, _GPS_IFD = 0x010F, 0x8825


def _picture(fmt: str = "JPEG", *, exif: bool = False, colour: tuple[int, int, int] = (0, 0, 0)):
    image = Image.new("RGB", (300, 200), colour)
    output = io.BytesIO()
    if exif:
        tags = Image.Exif()
        tags[_MAKE] = "ACME Phone"
        tags.get_ifd(_GPS_IFD)[2] = (48.0, 51.0, 24.0)  # GPSLatitude
        image.save(output, format=fmt, exif=tags.tobytes())
    else:
        image.save(output, format=fmt)
    return output.getvalue()


class _Ledger:
    """One registered user with an account and a category, writing straight to the test DB."""

    def __init__(self, client: TestClient, tmp_path: Path, email: str = "amelie@example.com"):
        self.client = client
        self.db_path = tmp_path / "test.db"
        user = register_user(client, email)
        self.headers = user.headers
        self.user_id = user.user_id
        self.account_id = client.post(
            "/api/v1/accounts",
            json={
                "name": "Compte courant",
                "type": "checking",
                "institution": "Banque Exemple",
                "opening_balance_minor": 0,
            },
            headers=self.headers,
        ).json()["id"]
        self.category_id = client.post(
            "/api/v1/categories",
            json={"name": "Loisirs", "kind": "expense", "icon": "movie", "color": "cat3"},
            headers=self.headers,
        ).json()["id"]

    def rule(self, pattern: str, priority: int = 1, *, enabled: bool = True) -> str:
        response = self.client.post(
            "/api/v1/rules",
            json={
                "priority": priority,
                "match_field": "description_clean",
                "match_type": "contains",
                "pattern": pattern,
                "category_id": self.category_id,
                "enabled": enabled,
            },
            headers=self.headers,
        )
        assert response.status_code == 201, response.json()
        return response.json()["id"]

    def upload(self, rule_id: str, data: bytes | None = None):
        return self.client.put(
            f"/api/v1/rules/{rule_id}/logo",
            headers=self.headers,
            files={"file": ("logo.jpg", data or _picture(), "image/jpeg")},
        )


@pytest.fixture
def ledger(client: TestClient, tmp_path: Path) -> _Ledger:
    return _Ledger(client, tmp_path)


def _logo(ledger: _Ledger, rule_id: str, headers: dict[str, str] | None = None):
    return ledger.client.get(f"/api/v1/rules/{rule_id}/logo", headers=headers or ledger.headers)


def test_an_uploaded_logo_is_served_as_a_png_without_metadata_until_removed(
    ledger: _Ledger,
) -> None:
    rule_id = ledger.rule("CINEMA")

    uploaded = ledger.upload(rule_id, _picture(exif=True))

    assert uploaded.status_code == 200
    stamp = uploaded.json()["logo_updated_at"]
    assert stamp is not None
    listed = ledger.client.get("/api/v1/rules", headers=ledger.headers).json()
    assert listed[0]["logo_updated_at"] == stamp

    fetched = _logo(ledger, rule_id)
    assert fetched.headers["content-type"] == "image/png"
    with Image.open(io.BytesIO(fetched.content)) as image:
        assert (image.format, image.size) == ("PNG", (256, 256))
        assert len(image.getexif()) == 0
        assert "exif" not in image.info

    removed = ledger.client.delete(f"/api/v1/rules/{rule_id}/logo", headers=ledger.headers)
    assert removed.json()["logo_updated_at"] is None
    assert _logo(ledger, rule_id).json()["error"]["code"] == "RULE_LOGO_NOT_FOUND"


def test_the_logo_is_served_with_an_etag(ledger: _Ledger) -> None:
    rule_id = ledger.rule("CINEMA")
    ledger.upload(rule_id, _picture(colour=(0, 0, 0)))
    first = _logo(ledger, rule_id)
    etag = {**ledger.headers, "If-None-Match": first.headers["etag"]}

    assert ledger.client.get(f"/api/v1/rules/{rule_id}/logo", headers=etag).status_code == 304

    ledger.upload(rule_id, _picture(colour=(255, 255, 255)))
    second = ledger.client.get(f"/api/v1/rules/{rule_id}/logo", headers=etag)
    assert second.status_code == 200
    assert second.content != first.content


def test_a_bad_or_too_large_upload_is_refused(
    ledger: _Ledger, monkeypatch: pytest.MonkeyPatch
) -> None:
    rule_id = ledger.rule("CINEMA")

    not_a_picture = ledger.upload(rule_id, b"plain text")
    monkeypatch.setattr(logos_module, "MAX_UPLOAD_BYTES", 100)
    too_large = ledger.upload(rule_id)

    assert (not_a_picture.status_code, not_a_picture.json()["error"]["code"]) == (
        422,
        "RULE_LOGO_INVALID_IMAGE",
    )
    assert (too_large.status_code, too_large.json()["error"]["code"]) == (
        413,
        "RULE_LOGO_TOO_LARGE",
    )
    assert _logo(ledger, rule_id).status_code == 404


def test_another_users_rule_logo_is_out_of_reach(ledger: _Ledger, client: TestClient) -> None:
    rule_id = ledger.rule("CINEMA")
    ledger.upload(rule_id)
    intruder = register_user(client, "bastien@example.com").headers
    url = f"/api/v1/rules/{rule_id}/logo"

    assert client.get(url, headers=intruder).status_code == 404
    upload = client.put(
        url, headers=intruder, files={"file": ("logo.jpg", _picture(), "image/jpeg")}
    )
    assert upload.status_code == 404
    assert client.delete(url, headers=intruder).status_code == 404


def test_transactions_show_the_logo_of_the_first_matching_rule_that_has_one(
    ledger: _Ledger,
) -> None:
    no_logo = ledger.rule("CINEMA", 1)  # matches first, but has no logo
    second = ledger.rule("CINEMA LUM", 2)
    third = ledger.rule("LUMIERE", 3)
    for rule_id in (second, third):
        ledger.upload(rule_id)
    ofx = b"""<OFX><BANKMSGSRSV1><STMTTRNRS><STMTRS><CURDEF>EUR
<BANKTRANLIST>
<STMTTRN><TRNAMT>-13.99<DTPOSTED>20260205<FITID>L1<NAME>CINEMA LUMIERE</STMTTRN>
<STMTTRN><TRNAMT>-4.20<DTPOSTED>20260206<FITID>L2<NAME>BOULANGERIE DU COIN</STMTTRN>
</BANKTRANLIST></STMTRS></STMTTRNRS></BANKMSGSRSV1></OFX>"""
    ledger.client.post(
        "/api/v1/imports",
        headers=ledger.headers,
        data={"account_id": ledger.account_id},
        files={"file": ("releve.ofx", ofx, "application/octet-stream")},
    )

    items = ledger.client.get("/api/v1/transactions", headers=ledger.headers).json()["items"]

    logos = {item["description_clean"]: item["logo_rule_id"] for item in items}
    assert logos == {"CINEMA LUMIERE": second, "BOULANGERIE DU COIN": None}
    assert no_logo not in logos.values()


def test_a_logo_goes_with_its_rule_and_with_a_reset(ledger: _Ledger) -> None:
    deleted = ledger.rule("CINEMA")
    ledger.upload(deleted)
    kept = ledger.rule("THEATRE", 2)
    ledger.upload(kept)

    assert (
        ledger.client.delete(f"/api/v1/rules/{deleted}", headers=ledger.headers).status_code == 204
    )
    assert _logo(ledger, deleted).status_code == 404
    assert _logo(ledger, kept).status_code == 200

    assert ledger.client.post("/api/v1/database/reset", headers=ledger.headers).status_code == 200
    assert _logo(ledger, kept).status_code == 404


def test_backup_and_restore_keep_the_logos(ledger: _Ledger) -> None:
    rule_id = ledger.rule("CINEMA")
    ledger.upload(rule_id)
    before = _logo(ledger, rule_id).content
    archive = ledger.client.post("/api/v1/backup/export", headers=ledger.headers).content
    ledger.client.delete(f"/api/v1/rules/{rule_id}/logo", headers=ledger.headers)

    restored = ledger.client.post(
        "/api/v1/backup/restore",
        headers=ledger.headers,
        files={"file": ("sauvegarde.bastide", archive, "application/zip")},
    )

    assert restored.status_code == 200, restored.json()
    assert _logo(ledger, rule_id).content == before
