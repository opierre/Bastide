"""Accounts of the app's users: register, login, recovery, profile, password, email, preferences."""

import re

import pytest
from fastapi.testclient import TestClient

PASSWORD = "correct-horse-battery-staple"
NEW_PASSWORD = "another-long-passphrase"
SHORT_PASSWORD = "a" * 11
REGISTER_PAYLOAD = {
    "email": "amelie@example.com",
    "password": PASSWORD,
    "display_name": "Amelie",
    "locale": "fr",
    "currency": "eur",
}
RECOVERY_CODE = re.compile(r"([0-9A-HJKMNP-TV-Z]{4}-){4}[0-9A-HJKMNP-TV-Z]{4}")


def _register(client: TestClient, **overrides: str) -> dict:
    response = client.post("/api/v1/auth/register", json={**REGISTER_PAYLOAD, **overrides})
    assert response.status_code == 201, response.json()
    return response.json()


def _bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _login(client: TestClient, identifier: str = "amelie@example.com", password: str = PASSWORD):
    return client.post("/api/v1/auth/login", json={"identifier": identifier, "password": password})


def _me(client: TestClient, token: str) -> int:
    return client.get("/api/v1/auth/me", headers=_bearer(token)).status_code


def _reset(
    client: TestClient,
    code: str,
    new_password: str = NEW_PASSWORD,
    identifier: str = "amelie@example.com",
):
    return client.post(
        "/api/v1/auth/password-reset",
        json={"identifier": identifier, "recovery_code": code, "new_password": new_password},
    )


# --- register and login ---------------------------------------------------------------------


def test_a_user_registers_logs_in_by_email_or_name_and_logs_out(client: TestClient) -> None:
    response = client.post(
        "/api/v1/auth/register",
        json={
            **REGISTER_PAYLOAD,
            "email": " Amelie@Example.com ",
            "display_name": "  Camille   Dubois ",
        },
    )
    assert response.status_code == 201
    body = response.json()
    assert PASSWORD not in response.text
    assert "password_hash" not in body["user"]
    assert body["user"]["display_name"] == "Camille Dubois"
    assert (body["user"]["locale"], body["user"]["currency"]) == ("fr", "EUR")
    assert RECOVERY_CODE.fullmatch(body["recovery_code"])

    # Both identifiers ignore case and surrounding spaces.
    for identifier in (
        "amelie@example.com",
        " AMELIE@EXAMPLE.COM ",
        "camille dubois",
        " CAMILLE   DUBOIS ",
    ):
        assert _login(client, identifier).status_code == 200

    token = _login(client).json()["token"]
    me = client.get("/api/v1/auth/me", headers=_bearer(token)).json()
    assert me["user"]["email"] == "amelie@example.com"

    assert client.post("/api/v1/auth/logout", headers=_bearer(token)).status_code == 204
    assert _me(client, token) == 401


@pytest.mark.parametrize(
    "overrides",
    [
        {"display_name": "ab"},
        {"display_name": "a" * 33},
        {"display_name": "amélie"},
        {"display_name": "amelie@home"},
        {"display_name": "ame\tlie"},
        {"email": "amelie"},
        {"locale": "de"},
        {"currency": "NOPE"},
    ],
)
def test_register_refuses_a_malformed_field(client: TestClient, overrides: dict) -> None:
    response = client.post("/api/v1/auth/register", json={**REGISTER_PAYLOAD, **overrides})

    assert response.status_code == 422


def test_register_refuses_a_password_under_twelve_characters(client: TestClient) -> None:
    short = client.post(
        "/api/v1/auth/register", json={**REGISTER_PAYLOAD, "password": SHORT_PASSWORD}
    )
    assert short.status_code == 422
    assert short.json()["error"]["code"] == "PASSWORD_TOO_SHORT"
    assert short.json()["error"]["details"] == {"min_length": 12}

    assert _register(client, password="a" * 12)["user"]["email"] == "amelie@example.com"


@pytest.mark.parametrize(
    ("overrides", "code"),
    [
        ({"display_name": "other"}, "EMAIL_TAKEN"),
        ({"email": " AMELIE@Example.com ", "display_name": "other"}, "EMAIL_TAKEN"),
        ({"email": "other@example.com", "display_name": "camille  DUBOIS"}, "DISPLAY_NAME_TAKEN"),
    ],
)
def test_register_refuses_a_taken_email_or_name(
    client: TestClient, overrides: dict, code: str
) -> None:
    _register(client, display_name="Camille Dubois")

    response = client.post("/api/v1/auth/register", json={**REGISTER_PAYLOAD, **overrides})

    assert response.status_code == 409
    assert response.json()["error"]["code"] == code


def test_availability_reports_what_is_free_before_registering(client: TestClient) -> None:
    def availability(**fields: str) -> dict:
        return client.post("/api/v1/auth/availability", json=fields).json()

    assert availability(email="amelie@example.com", display_name="Amelie") == {
        "email_available": True,
        "display_name_available": True,
    }
    _register(client)
    assert availability(email=" Amelie@EXAMPLE.com ", display_name=" AMELIE ") == {
        "email_available": False,
        "display_name_available": False,
    }
    assert availability(display_name="Camille") == {
        "email_available": None,
        "display_name_available": True,
    }


def test_wrong_credentials_and_bad_tokens_are_refused(client: TestClient) -> None:
    _register(client)

    for identifier, password in [
        ("amelie@example.com", "not-the-password"),
        ("amelie", "not-the-password"),
        ("nobody@example.com", PASSWORD),
    ]:
        response = _login(client, identifier, password)
        assert response.status_code == 401
        assert response.json()["error"]["code"] == "INVALID_CREDENTIALS"

    for headers in ({}, _bearer("not-a-real-token")):
        response = client.get("/api/v1/auth/me", headers=headers)
        assert response.status_code == 401
        assert response.json()["error"]["code"] == "AUTH_ERROR"


# --- recovery code ----------------------------------------------------------------------------


def test_a_password_reset_signs_out_everywhere_and_issues_a_new_code(client: TestClient) -> None:
    body = _register(client)

    first = _reset(client, body["recovery_code"], identifier=" AMELIE@Example.com ")
    assert first.status_code == 200
    assert _me(client, body["token"]) == 401
    assert _me(client, first.json()["token"]) == 200
    assert _login(client).status_code == 401
    assert _login(client, password=NEW_PASSWORD).status_code == 200

    # The code is spent; the new one works, as typed by hand, by display name.
    assert first.json()["recovery_code"] != body["recovery_code"]
    assert _reset(client, body["recovery_code"]).json()["error"]["code"] == "INVALID_RECOVERY_CODE"
    typed = first.json()["recovery_code"].replace("-", " ").lower()
    assert _reset(client, typed, identifier="Amelie").status_code == 200


def test_a_password_reset_with_a_bad_code_or_short_password_changes_nothing(
    client: TestClient,
) -> None:
    body = _register(client)

    wrong_code = _reset(client, "0000-0000-0000-0000-0000")
    unknown_user = _reset(client, "0000-0000-0000-0000-0000", identifier="nobody@example.com")
    for response in (wrong_code, unknown_user):
        assert response.status_code == 401
        assert response.json()["error"]["code"] == "INVALID_RECOVERY_CODE"

    # The length is checked first, even against a wrong code.
    for code in (body["recovery_code"], "0000-0000-0000-0000-0000"):
        assert _reset(client, code, SHORT_PASSWORD).json()["error"]["code"] == "PASSWORD_TOO_SHORT"

    assert _login(client).status_code == 200
    assert _reset(client, body["recovery_code"]).status_code == 200


def test_regenerating_the_recovery_code_retires_the_old_one(client: TestClient) -> None:
    body = _register(client)
    url = "/api/v1/auth/recovery-code"

    refused = client.post(
        url, json={"password": "not-the-password"}, headers=_bearer(body["token"])
    )
    assert refused.status_code == 401

    response = client.post(url, json={"password": PASSWORD}, headers=_bearer(body["token"]))
    new_code = response.json()["recovery_code"]
    assert new_code != body["recovery_code"]
    assert _reset(client, body["recovery_code"]).status_code == 401
    assert _reset(client, new_code).status_code == 200


# --- profile, password, email -------------------------------------------------------------------


def test_renaming_changes_the_login_name(client: TestClient) -> None:
    body = _register(client)
    _register(client, email="bruno@example.com", display_name="bruno")
    headers = _bearer(body["token"])

    renamed = client.patch(
        "/api/v1/auth/me", json={"display_name": "Camille  Dubois"}, headers=headers
    )
    assert renamed.json()["user"]["display_name"] == "Camille Dubois"
    assert _login(client, "camille dubois").status_code == 200
    assert _login(client, "amelie").status_code == 401

    taken = client.patch("/api/v1/auth/me", json={"display_name": "Bruno"}, headers=headers)
    assert (taken.status_code, taken.json()["error"]["code"]) == (409, "DISPLAY_NAME_TAKEN")
    malformed = client.patch("/api/v1/auth/me", json={"display_name": "Camille!"}, headers=headers)
    assert malformed.status_code == 422


def test_changing_the_password_keeps_this_session_and_the_recovery_code(
    client: TestClient,
) -> None:
    body = _register(client)
    other_token = _login(client).json()["token"]

    response = client.put(
        "/api/v1/auth/me/password",
        json={"current_password": PASSWORD, "new_password": NEW_PASSWORD},
        headers=_bearer(body["token"]),
    )

    assert response.status_code == 204
    assert _login(client).status_code == 401
    assert _login(client, password=NEW_PASSWORD).status_code == 200
    assert _me(client, body["token"]) == 200
    assert _me(client, other_token) == 401
    assert _reset(client, body["recovery_code"], "yet-another-passphrase").status_code == 200


@pytest.mark.parametrize(
    ("current", "new", "status", "code"),
    [
        ("not-the-password", NEW_PASSWORD, 401, "INVALID_CREDENTIALS"),
        # The length is checked before the current password.
        ("not-the-password", SHORT_PASSWORD, 422, "PASSWORD_TOO_SHORT"),
    ],
)
def test_a_refused_password_change_keeps_the_old_password(
    client: TestClient, current: str, new: str, status: int, code: str
) -> None:
    body = _register(client)

    response = client.put(
        "/api/v1/auth/me/password",
        json={"current_password": current, "new_password": new},
        headers=_bearer(body["token"]),
    )

    assert (response.status_code, response.json()["error"]["code"]) == (status, code)
    assert _login(client).status_code == 200


def test_changing_the_email_changes_the_login_and_keeps_the_sessions(client: TestClient) -> None:
    body = _register(client)
    other_token = _login(client).json()["token"]

    response = client.put(
        "/api/v1/auth/me/email",
        json={"email": "  Amelie.R@Example.org ", "current_password": PASSWORD},
        headers=_bearer(body["token"]),
    )

    assert response.json()["user"]["email"] == "amelie.r@example.org"
    assert _login(client, "AMELIE.R@example.org").status_code == 200
    assert _login(client, "amelie@example.com").status_code == 401
    assert _me(client, body["token"]) == _me(client, other_token) == 200


@pytest.mark.parametrize(
    ("email", "current", "status", "code"),
    [
        ("bruno@example.com", PASSWORD, 409, "EMAIL_TAKEN"),
        (" Bruno@EXAMPLE.com ", PASSWORD, 409, "EMAIL_TAKEN"),
        ("amelie@example", PASSWORD, 422, "EMAIL_INVALID"),
        ("ame lie@example.com", PASSWORD, 422, "EMAIL_INVALID"),
        ("a" * 250 + "@example.com", PASSWORD, 422, "EMAIL_INVALID"),
        ("amelie.r@example.org", "not-the-password", 401, "INVALID_CREDENTIALS"),
        # The address is checked before the password.
        ("amelie", "not-the-password", 422, "EMAIL_INVALID"),
    ],
)
def test_a_refused_email_change_keeps_the_old_email(
    client: TestClient, email: str, current: str, status: int, code: str
) -> None:
    body = _register(client)
    _register(client, email="bruno@example.com", display_name="bruno")

    response = client.put(
        "/api/v1/auth/me/email",
        json={"email": email, "current_password": current},
        headers=_bearer(body["token"]),
    )

    assert (response.status_code, response.json()["error"]["code"]) == (status, code)
    assert _login(client).status_code == 200


# --- display preferences ------------------------------------------------------------------------


def test_theme_and_text_size_are_saved_per_user(client: TestClient) -> None:
    amelie = _bearer(_register(client)["token"])
    bruno = _bearer(_register(client, email="bruno@example.com", display_name="bruno")["token"])

    def user(headers: dict[str, str]) -> dict:
        return client.get("/api/v1/auth/me", headers=headers).json()["user"]

    assert (user(amelie)["theme"], user(amelie)["text_size"]) == ("dark", "large")

    theme = client.put("/api/v1/auth/me/theme", headers=amelie, json={"theme": "light"})
    size = client.put("/api/v1/auth/me/text-size", headers=amelie, json={"text_size": "xlarge"})

    assert theme.json()["user"]["theme"] == "light"
    assert size.json()["user"]["text_size"] == "xlarge"
    assert (user(amelie)["theme"], user(amelie)["text_size"]) == ("light", "xlarge")
    assert (user(bruno)["theme"], user(bruno)["text_size"]) == ("dark", "large")


@pytest.mark.parametrize(
    ("url", "body"),
    [
        ("/api/v1/auth/me/theme", {"theme": "sepia"}),
        ("/api/v1/auth/me/theme", {"theme": "DARK"}),
        ("/api/v1/auth/me/text-size", {"text_size": "small"}),
        ("/api/v1/auth/me/text-size", {"text_size": "normal"}),
        ("/api/v1/auth/me/text-size", {"text_size": 2}),
    ],
)
def test_an_unknown_preference_is_refused(client: TestClient, url: str, body: dict) -> None:
    headers = _bearer(_register(client)["token"])

    assert client.put(url, headers=headers, json=body).status_code == 422
