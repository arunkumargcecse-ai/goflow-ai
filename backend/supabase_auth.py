"""Supabase access-token verification for Project VEL.

Only asymmetric Supabase signing keys are accepted. Tokens are verified against
the project's JWKS, issuer, audience and expiry; unverified JWT payloads are
never used for authorization.
"""
from __future__ import annotations

import os
from functools import lru_cache
from typing import Any
from urllib.parse import urlparse

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt import PyJWKClient, PyJWKClientConnectionError, PyJWTError

_bearer = HTTPBearer(auto_error=False)


def _supabase_url() -> str:
    value = os.getenv("SUPABASE_URL", "").strip().rstrip("/")
    parsed = urlparse(value)
    if parsed.scheme != "https" or not parsed.netloc:
        raise HTTPException(503, "Supabase Auth is not configured.")
    return value


@lru_cache(maxsize=8)
def _jwks_client(jwks_url: str) -> PyJWKClient:
    return PyJWKClient(jwks_url, cache_keys=True, lifespan=300)


def verify_access_token(token: str) -> dict[str, Any]:
    """Verify a Supabase JWT and return trusted claims."""
    if not token or len(token) > 16_384:
        raise HTTPException(401, "Invalid or expired Supabase access token.")

    base_url = _supabase_url()
    issuer = os.getenv("SUPABASE_JWT_ISSUER", f"{base_url}/auth/v1")
    audience = os.getenv("SUPABASE_JWT_AUDIENCE", "authenticated")
    jwks_url = f"{base_url}/auth/v1/.well-known/jwks.json"
    try:
        signing_key = _jwks_client(jwks_url).get_signing_key_from_jwt(token)
        claims = jwt.decode(
            token,
            signing_key.key,
            algorithms=["ES256", "RS256", "EdDSA"],
            audience=audience,
            issuer=issuer,
            options={"require": ["exp", "iat", "sub", "iss", "aud"]},
            leeway=30,
        )
    except PyJWKClientConnectionError as exc:
        # A provider/JWKS outage is not evidence that the user's token is invalid.
        raise HTTPException(503, "Supabase Auth key service is temporarily unavailable.") from exc
    except PyJWTError as exc:
        # Do not leak token parsing or key details to callers.
        raise HTTPException(401, "Invalid or expired Supabase access token.") from exc

    if claims.get("role") != "authenticated" or not isinstance(claims.get("sub"), str):
        raise HTTPException(401, "A signed-in Supabase user token is required.")
    return claims


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer),
) -> dict[str, Any]:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(401, "Bearer authentication is required.")
    claims = verify_access_token(credentials.credentials)
    # Keep the original bearer token request-scoped for RLS-protected Supabase calls.
    return {**claims, "_access_token": credentials.credentials}
