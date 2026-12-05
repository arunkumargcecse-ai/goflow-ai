from __future__ import annotations

import os
import unittest
from unittest.mock import patch
from fastapi import HTTPException

import account_routes


class AccountRouteTests(unittest.TestCase):
    def setUp(self):
        self.old_url = os.environ.get("SUPABASE_URL")
        self.old_key = os.environ.get("SUPABASE_ANON_KEY")
        os.environ["SUPABASE_URL"] = "https://example.supabase.co"
        os.environ["SUPABASE_ANON_KEY"] = "sb_publishable_test"
        self.user = {"sub": "user-123", "role": "authenticated", "_access_token": "signed.jwt"}

    def tearDown(self):
        for name, value in (("SUPABASE_URL", self.old_url), ("SUPABASE_ANON_KEY", self.old_key)):
            if value is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = value

    def test_requests_forward_verified_user_jwt_and_public_key(self):
        with patch("account_routes.httpx.request") as request:
            request.return_value.status_code = 200
            request.return_value.content = b"[]"
            request.return_value.json.return_value = []
            account_routes._request("GET", "/rest/v1/vel_projects", self.user)
        headers = request.call_args.kwargs["headers"]
        self.assertEqual(headers["Authorization"], "Bearer signed.jwt")
        self.assertEqual(headers["apikey"], "sb_publishable_test")

    def test_missing_request_token_is_rejected(self):
        with self.assertRaises(HTTPException) as error:
            account_routes._headers({"sub": "user-123"})
        self.assertEqual(error.exception.status_code, 401)

    def test_missing_supabase_public_key_fails_closed(self):
        os.environ.pop("SUPABASE_ANON_KEY", None)
        with self.assertRaises(HTTPException) as error:
            account_routes._config()
        self.assertEqual(error.exception.status_code, 503)


if __name__ == "__main__":
    unittest.main()
