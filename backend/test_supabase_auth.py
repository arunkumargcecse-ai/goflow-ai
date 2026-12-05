from __future__ import annotations

import os
from unittest.mock import patch

import pytest
from fastapi import HTTPException

import supabase_auth


def test_auth_not_configured_fails_closed(monkeypatch):
    monkeypatch.delenv("SUPABASE_URL", raising=False)
    with pytest.raises(HTTPException) as error:
        supabase_auth.verify_access_token("not-a-token")
    assert error.value.status_code == 503


def test_invalid_token_fails_closed(monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    with pytest.raises(HTTPException) as error:
        supabase_auth.verify_access_token("not-a-jwt")
    assert error.value.status_code == 401


def test_unverified_payload_is_never_accepted(monkeypatch):
    monkeypatch.setenv("SUPABASE_URL", "https://example.supabase.co")
    # A syntactically valid unsigned JWT must not bypass signature validation.
    import jwt
    token = jwt.encode(
        {"sub": "00000000-0000-0000-0000-000000000001",
         "role": "authenticated", "aud": "authenticated",
         "iss": "https://example.supabase.co/auth/v1", "iat": 1, "exp": 9999999999},
        key="", algorithm="none",
    )
    with pytest.raises(HTTPException) as error:
        supabase_auth.verify_access_token(token)
    assert error.value.status_code == 401
