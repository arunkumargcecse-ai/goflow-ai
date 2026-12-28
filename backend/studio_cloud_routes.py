"""JWT- and RLS-scoped persistence APIs for Project VEL Studio.

These endpoints intentionally manage durable metadata only. They do not expose
legacy SQLite records, local filesystem paths, ComfyUI prompt IDs, or worker
outputs. RLS and composite owner foreign keys remain the authorization boundary.
"""
from __future__ import annotations

from typing import Any
from uuid import UUID
from urllib.parse import quote

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from account_routes import _request, _rows
from supabase_auth import get_current_user

router = APIRouter(prefix="/studio-cloud", tags=["Project VEL Studio cloud"])


class ShotMapCreate(BaseModel):
    project_id: UUID | None = None
    reference_asset_id: UUID
    map_data: dict[str, Any] = Field(default_factory=dict)


class AnalysisCreate(BaseModel):
    project_id: UUID | None = None
    reference_asset_id: UUID
    analysis_data: dict[str, Any] = Field(default_factory=dict)


class RenderCreate(BaseModel):
    project_id: UUID | None = None
    source_asset_id: UUID | None = None
    request_data: dict[str, Any] = Field(default_factory=dict)


def _list(table: str, user: dict[str, Any]) -> list[dict[str, Any]]:
    return _rows(_request(
        "GET", f"/rest/v1/{table}", user,
        params={"select": "*", "order": "created_at.desc", "limit": "100"},
    ))


def _get(table: str, record_id: UUID, user: dict[str, Any]) -> dict[str, Any]:
    rows = _rows(_request(
        "GET", f"/rest/v1/{table}", user,
        params={"select": "*", "id": f"eq.{quote(str(record_id), safe='')}", "limit": "1"},
    ))
    if not rows:
        raise HTTPException(404, "Studio record not found.")
    return rows[0]


def _create(table: str, payload: dict[str, Any], user: dict[str, Any]) -> dict[str, Any]:
    rows = _rows(_request(
        "POST", f"/rest/v1/{table}", user, params={"select": "*"},
        json={**payload, "user_id": user["sub"]},
        headers={"Prefer": "return=representation"},
    ))
    if not rows:
        raise HTTPException(502, "Studio record was not returned after creation.")
    return rows[0]


@router.get("/shot-maps")
def list_shot_maps(user: dict = Depends(get_current_user)):
    return _list("vel_studio_shot_maps", user)


@router.post("/shot-maps", status_code=201)
def create_shot_map(payload: ShotMapCreate, user: dict = Depends(get_current_user)):
    return _create("vel_studio_shot_maps", payload.model_dump(mode="json"), user)


@router.get("/shot-maps/{record_id}")
def get_shot_map(record_id: UUID, user: dict = Depends(get_current_user)):
    return _get("vel_studio_shot_maps", record_id, user)


@router.get("/analyses")
def list_analyses(user: dict = Depends(get_current_user)):
    return _list("vel_studio_analyses", user)


@router.post("/analyses", status_code=201)
def create_analysis(payload: AnalysisCreate, user: dict = Depends(get_current_user)):
    return _create("vel_studio_analyses", payload.model_dump(mode="json"), user)


@router.get("/analyses/{record_id}")
def get_analysis(record_id: UUID, user: dict = Depends(get_current_user)):
    return _get("vel_studio_analyses", record_id, user)


@router.get("/renders")
def list_renders(user: dict = Depends(get_current_user)):
    return _list("vel_studio_renders", user)


@router.post("/renders", status_code=201)
def create_render(payload: RenderCreate, user: dict = Depends(get_current_user)):
    data = {
        **payload.model_dump(mode="json"),
        "status": "queued",
        "progress": 0,
        "result_data": {},
    }
    return _create("vel_studio_renders", data, user)


@router.get("/renders/{record_id}")
def get_render(record_id: UUID, user: dict = Depends(get_current_user)):
    return _get("vel_studio_renders", record_id, user)
