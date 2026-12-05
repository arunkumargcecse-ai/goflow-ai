from __future__ import annotations

import os
import unittest
from types import SimpleNamespace
from unittest.mock import patch

import jwt
from fastapi import HTTPException

import supabase_auth


class SupabaseAuthTests(unittest.TestCase):
    def setUp(self):
        self.old_url = os.environ.get("SUPABASE_URL")
        os.environ["SUPABASE_URL"] = "https://example.supabase.co"

    def tearDown(self):
        if self.old_url is None:
            os.environ.pop("SUPABASE_URL", None)
        else:
            os.environ["SUPABASE_URL"] = self.old_url
        supabase_auth._jwks_client.cache_clear()

    def test_auth_not_configured_fails_closed(self):
        os.environ.pop("SUPABASE_URL", None)
        with self.assertRaises(HTTPException) as error:
            supabase_auth.verify_access_token("not-a-token")
        self.assertEqual(error.exception.status_code, 503)

    def test_invalid_token_fails_closed(self):
        with self.assertRaises(HTTPException) as error:
            supabase_auth.verify_access_token("not-a-jwt")
        self.assertEqual(error.exception.status_code, 401)

    def test_unsigned_token_is_rejected(self):
        token = jwt.encode(
            {"sub": "00000000-0000-0000-0000-000000000001",
             "role": "authenticated", "aud": "authenticated",
             "iss": "https://example.supabase.co/auth/v1",
             "iat": 1, "exp": 9999999999},
            key="", algorithm="none",
        )
        # Isolate JWT algorithm validation from a real network/JWKS dependency.
        with patch.object(supabase_auth, "_jwks_client") as client:
            client.return_value.get_signing_key_from_jwt.return_value = SimpleNamespace(
                key="not-used-because-algorithm-is-rejected"
            )
            with self.assertRaises(HTTPException) as error:
                supabase_auth.verify_access_token(token)
        self.assertEqual(error.exception.status_code, 401)


if __name__ == "__main__":
    unittest.main()
