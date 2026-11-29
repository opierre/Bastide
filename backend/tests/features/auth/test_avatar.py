"""The user's avatar: a preset or monogram choice, or an uploaded picture."""

import io

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.features.auth import avatar as avatar_module
from tests.api import register

AVATAR_URL = "/api/v1/auth/me/avatar"
CHOICE_URL = "/api/v1/auth/me/avatar-choice"

# EXIF tags a phone photo carries: camera make, orientation, and the GPS sub-IFD.
_MAKE, _ORIENTATION, _GPS_IFD = 0x010F, 0x0112, 0x8825


def _picture(fmt: str = "JPEG", size: tuple[int, int] = (400, 300), *, exif: bool = False) -> bytes:
    image = Image.new("RGB", size, (79, 70, 229))
    output = io.BytesIO()
    if exif:
        tags = Image.Exif()
        tags[_MAKE] = "ACME Phone"
        tags[_ORIENTATION] = 1
        tags.get_ifd(_GPS_IFD)[2] = (48.0, 51.0, 24.0)  # GPSLatitude
        image.save(output, format=fmt, exif=tags.tobytes())
    else:
        image.save(output, format=fmt)
    return output.getvalue()


def _upload(client: TestClient, headers: dict[str, str], data: bytes, name: str = "me.jpg"):
    return client.put(AVATAR_URL, headers=headers, files={"file": (name, data, "image/jpeg")})


def _avatar(client: TestClient, headers: dict[str, str]) -> str:
    return client.get("/api/v1/auth/me", headers=headers).json()["user"]["avatar"]


def test_an_uploaded_photo_becomes_a_square_png_without_metadata_until_removed(
    client: TestClient,
) -> None:
    headers = register(client)
    assert _avatar(client, headers) == "monogram"
    assert client.get(AVATAR_URL, headers=headers).json()["error"]["code"] == "AVATAR_NOT_FOUND"
    client.put(CHOICE_URL, headers=headers, json={"avatar": "preset:cat1"})

    uploaded = _upload(client, headers, _picture(exif=True))
    assert uploaded.status_code == 200
    assert uploaded.json()["user"]["avatar"] == "image"

    fetched = client.get(AVATAR_URL, headers=headers)
    assert fetched.headers["content-type"] == "image/png"
    with Image.open(io.BytesIO(fetched.content)) as result:
        assert result.size == (256, 256)
        assert len(result.getexif()) == 0

    # Removing the picture brings back the choice it replaced.
    removed = client.delete(AVATAR_URL, headers=headers)
    assert removed.json()["user"]["avatar"] == "preset:cat1"
    assert client.get(AVATAR_URL, headers=headers).status_code == 404


def test_the_picture_is_served_with_an_etag(client: TestClient) -> None:
    headers = register(client)
    _upload(client, headers, _picture())
    etag = client.get(AVATAR_URL, headers=headers).headers["etag"]

    cached = client.get(AVATAR_URL, headers={**headers, "If-None-Match": etag})
    assert (cached.status_code, cached.content) == (304, b"")

    _upload(client, headers, _picture("PNG"))
    assert client.get(AVATAR_URL, headers=headers).headers["etag"] != etag


def test_choosing_a_preset_drops_the_picture(client: TestClient) -> None:
    headers = register(client)
    _upload(client, headers, _picture())

    response = client.put(CHOICE_URL, headers=headers, json={"avatar": "preset:cat5"})

    assert response.json()["user"]["avatar"] == "preset:cat5"
    assert client.get(AVATAR_URL, headers=headers).status_code == 404


@pytest.mark.parametrize(
    "choice", ["image", "preset:unknown", "preset:cat0", "preset:cyan", "cat1", ""]
)
def test_an_unknown_choice_is_refused(client: TestClient, choice: str) -> None:
    headers = register(client)

    assert client.put(CHOICE_URL, headers=headers, json={"avatar": choice}).status_code == 422
    assert _avatar(client, headers) == "monogram"


def test_a_gif_is_refused_and_keeps_the_current_picture(client: TestClient) -> None:
    headers = register(client)
    _upload(client, headers, _picture())
    before = client.get(AVATAR_URL, headers=headers).content

    response = _upload(client, headers, _picture("GIF"), name="me.gif")

    assert response.status_code == 422
    assert response.json()["error"]["code"] == "AVATAR_INVALID_IMAGE"
    assert client.get(AVATAR_URL, headers=headers).content == before


def test_a_too_large_upload_is_refused_with_413(
    client: TestClient, monkeypatch: pytest.MonkeyPatch
) -> None:
    headers = register(client)
    monkeypatch.setattr(avatar_module, "MAX_UPLOAD_BYTES", 100)

    response = _upload(client, headers, _picture())

    assert response.status_code == 413
    assert response.json()["error"]["code"] == "AVATAR_TOO_LARGE"
    assert _avatar(client, headers) == "monogram"


def test_a_user_never_gets_another_users_picture(client: TestClient) -> None:
    amelie = register(client)
    bastien = register(client, email="bastien@example.com")
    _upload(client, amelie, _picture())

    assert client.get(AVATAR_URL, headers=bastien).status_code == 404
