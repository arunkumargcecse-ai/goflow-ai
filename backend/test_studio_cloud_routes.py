from __future__ import annotations

import unittest
from unittest.mock import patch
from uuid import UUID

from fastapi import HTTPException

import studio_cloud_routes as routes


USER = {"sub": "user-123", "role": "authenticated", "_access_token": "signed.jwt"}
ASSET_ID = UUID("11111111-1111-4111-8111-111111111111")
RECORD_ID = UUID("22222222-2222-4222-8222-222222222222")


class StudioCloudRouteTests(unittest.TestCase):
    def test_create_shot_map_assigns_verified_owner_and_uses_rls_request(self):
        payload = routes.ShotMapCreate(reference_asset_id=ASSET_ID, map_data={"shots": []})
        expected = {"id": str(RECORD_ID), "user_id": USER["sub"], "reference_asset_id": str(ASSET_ID)}
        with patch.object(routes, "_request", return_value=[expected]) as request:
            result = routes.create_shot_map(payload, USER)
        self.assertEqual(result, expected)
        args = request.call_args
        self.assertEqual(args.args[0], "POST")
        self.assertEqual(args.args[1], "/rest/v1/vel_studio_shot_maps")
        self.assertEqual(args.kwargs["json"]["user_id"], USER["sub"])
        self.assertEqual(args.kwargs["json"]["reference_asset_id"], str(ASSET_ID))
        self.assertEqual(args.kwargs["headers"]["Prefer"], "return=representation")

    def test_render_creation_is_queued_and_owner_scoped(self):
        payload = routes.RenderCreate(request_data={"workflow": "wan2.2-animate"})
        expected = {"id": str(RECORD_ID), "user_id": USER["sub"], "status": "queued", "progress": 0}
        with patch.object(routes, "_request", return_value=[expected]) as request:
            result = routes.create_render(payload, USER)
        self.assertEqual(result, expected)
        data = request.call_args.kwargs["json"]
        self.assertEqual(data["user_id"], USER["sub"])
        self.assertEqual(data["status"], "queued")
        self.assertEqual(data["progress"], 0)

    def test_record_hidden_by_rls_returns_404(self):
        with patch.object(routes, "_request", return_value=[]):
            with self.assertRaises(HTTPException) as error:
                routes.get_shot_map(RECORD_ID, USER)
        self.assertEqual(error.exception.status_code, 404)

    def test_list_uses_caller_bearer_request(self):
        with patch.object(routes, "_request", return_value=[]) as request:
            self.assertEqual(routes.list_renders(USER), [])
        self.assertEqual(request.call_args.args[2], USER)
        self.assertEqual(request.call_args.args[1], "/rest/v1/vel_studio_renders")


if __name__ == "__main__":
    unittest.main()
