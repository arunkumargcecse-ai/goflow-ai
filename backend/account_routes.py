"""User-scoped Project VEL APIs.

All PostgREST and Storage requests are made with the caller's verified Supabase
JWT and the public anon/publishable key. RLS remains the authorization boundary;
no service-role credential is accepted or stored here.
"""
from __future__ import annotations

import os
import re
import uuid
from typing import Any
from urllib.parse import quote

import httpx
from fastapi import APIRouter, Depends, File, HTTPException, Query, UploadFile
from pydantic import BaseModel, Field

from supabase_auth import get_current_user

router = APIRouter(prefix="/account", tags=["Project VEL account"])
BUCKET = "vel-assets"
MAX_MEDIA_BYTES = 100 * 1024 * 1024
_ALLOWED_MEDIA = {
    "video/mp4": ("reference_video", ".mp4"),
    "video/webm": ("reference_video", ".webm"),
    "video/quicktime": ("reference_video", ".mov"),
    "image/png": ("character_image", ".png"),
    "image/jpeg": ("character_image", ".jpg"),
    "image/webp": ("character_image", ".webp"),
    "audio/wav": ("audio", ".wav"),
    "audio/mpeg": ("audio", ".mp3"),
}


def _config() -> tuple[str, str]:
    base = os.getenv("SUPABASE_URL", "").strip().rstrip("/")
    key = (os.getenv("SUPABASE_ANON_KEY") or os.getenv("SUPABASE_PUBLISHABLE_KEY") or "").strip()
    if not base.startswith("https://") or not key:
        raise HTTPException(503, "Project VEL cloud account is not configured on the API.")
    return base, key


def _headers(user: dict[str, Any], *, prefer: str | None = None) -> dict[str, str]:
    token = user.get("_access_token")
    if not isinstance(token, str) or not token:
        raise HTTPException(401, "A verified bearer token is required.")
    _, key = _config()
    headers = {"apikey": key, "Authorization": f"Bearer {token}", "Content-Type": "application/json"}
    if prefer:
        headers["Prefer"] = prefer
    return headers


def _request(method: str, path: str, user: dict[str, Any], *, params=None, json=None, content=None, headers=None):
    base, _ = _config()
    outgoing = _headers(user)
    if headers:
        outgoing.update(headers)
    try:
        response = httpx.request(
            method, f"{base}{path}", headers=outgoing, params=params,
            json=json, content=content, timeout=45,
        )
    except httpx.HTTPError as exc:
        raise HTTPException(503, "Supabase cloud service is temporarily unavailable.") from exc
    if response.status_code >= 400:
        # Keep provider details out of the client response; do not leak table or policy internals.
        status = 404 if response.status_code == 404 else (403 if response.status_code in (401, 403) else 422)
        raise HTTPException(status, "Cloud operation was rejected by Supabase.")
    if response.status_code == 204 or not response.content:
        return None
    try:
        return response.json()
    except ValueError:
        return {"data": response.text}


def _rows(value):
    if not isinstance(value, list):
        raise HTTPException(502, "Unexpected cloud database response.")
    return value


class ProjectCreate(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    description: str = Field(default="", max_length=4000)
    project_data: dict[str, Any] = Field(default_factory=dict)


class CharacterCreate(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    project_id: str | None = None
    profile: dict[str, Any] = Field(default_factory=dict)
    reference_asset_id: str | None = None


class JobCreate(BaseModel):
    project_id: str | None = None
    character_id: str | None = None
    source_asset_id: str | None = None
    provider: str = Field(default="pending", max_length=80)
    workflow: str = Field(default="wan2.2-animate", max_length=120)
    request_data: dict[str, Any] = Field(default_factory=dict)


@router.get("/config")
def account_config():
    base, key = _config()
    return {"supabase_url": base, "supabase_publishable_key": key}


@router.get("/me")
def account_me(user: dict = Depends(get_current_user)):
    return {"id": user["sub"], "email": user.get("email"), "role": user.get("role")}


@router.get("/projects")
def list_projects(user: dict = Depends(get_current_user)):
    return _rows(_request("GET", "/rest/v1/vel_projects", user, params={"select": "*", "order": "updated_at.desc"}))


@router.post("/projects", status_code=201)
def create_project(payload: ProjectCreate, user: dict = Depends(get_current_user)):
    result = _request("POST", "/rest/v1/vel_projects", user,
        params={"select": "*"}, json={**payload.model_dump(), "user_id": user["sub"]},
        headers={"Prefer": "return=representation"})
    rows = _rows(result)
    if not rows:
        raise HTTPException(502, "Project was not returned after creation.")
    return rows[0]


@router.patch("/projects/{project_id}")
def update_project(project_id: str, payload: ProjectCreate, user: dict = Depends(get_current_user)):
    result = _request("PATCH", f"/rest/v1/vel_projects?id=eq.{quote(project_id, safe='')}", user,
        params={"select": "*"}, json=payload.model_dump(),
        headers={"Prefer": "return=representation"})
    rows = _rows(result)
    if not rows:
        raise HTTPException(404, "Project not found.")
    return rows[0]


@router.delete("/projects/{project_id}", status_code=204)
def delete_project(project_id: str, user: dict = Depends(get_current_user)):
    _request("DELETE", f"/rest/v1/vel_projects?id=eq.{quote(project_id, safe='')}", user)


@router.get("/characters")
def list_characters(project_id: str | None = Query(default=None), user: dict = Depends(get_current_user)):
    params = {"select": "*", "order": "created_at.desc"}
    if project_id:
        params["project_id"] = f"eq.{project_id}"
    return _rows(_request("GET", "/rest/v1/vel_characters", user, params=params))


@router.post("/characters", status_code=201)
def create_character(payload: CharacterCreate, user: dict = Depends(get_current_user)):
    rows = _rows(_request("POST", "/rest/v1/vel_characters", user,
        params={"select": "*"}, json={**payload.model_dump(), "user_id": user["sub"]},
        headers={"Prefer": "return=representation"}))
    if not rows:
        raise HTTPException(502, "Character was not returned after creation.")
    return rows[0]


@router.patch("/characters/{character_id}")
def update_character(character_id: str, payload: CharacterCreate, user: dict = Depends(get_current_user)):
    rows = _rows(_request("PATCH", f"/rest/v1/vel_characters?id=eq.{quote(character_id, safe='')}", user,
        params={"select": "*"}, json=payload.model_dump(),
        headers={"Prefer": "return=representation"}))
    if not rows:
        raise HTTPException(404, "Character not found.")
    return rows[0]


@router.delete("/characters/{character_id}", status_code=204)
def delete_character(character_id: str, user: dict = Depends(get_current_user)):
    _request("DELETE", f"/rest/v1/vel_characters?id=eq.{quote(character_id, safe='')}", user)


@router.get("/jobs")
def list_jobs(user: dict = Depends(get_current_user)):
    return _rows(_request("GET", "/rest/v1/vel_generation_jobs", user,
        params={"select": "*", "order": "created_at.desc", "limit": "100"}))


@router.post("/jobs", status_code=201)
def create_job(payload: JobCreate, user: dict = Depends(get_current_user)):
    data = {**payload.model_dump(), "user_id": user["sub"], "status": "queued", "progress": 0}
    rows = _rows(_request("POST", "/rest/v1/vel_generation_jobs", user,
        params={"select": "*"}, json=data, headers={"Prefer": "return=representation"}))
    if not rows:
        raise HTTPException(502, "Generation job was not returned after creation.")
    return rows[0]


@router.get("/jobs/{job_id}")
def get_job(job_id: str, user: dict = Depends(get_current_user)):
    rows = _rows(_request("GET", "/rest/v1/vel_generation_jobs", user,
        params={"select": "*", "id": f"eq.{quote(job_id, safe='')}", "limit": "1"}))
    if not rows:
        raise HTTPException(404, "Generation job not found.")
    return rows[0]


@router.post("/media", status_code=201)
async def upload_media(
    file: UploadFile = File(...),
    project_id: str | None = None,
    character_id: str | None = None,
    user: dict = Depends(get_current_user),
):
    content_type = (file.content_type or "").split(";")[0].lower()
    media_info = _ALLOWED_MEDIA.get(content_type)
    if not media_info:
        raise HTTPException(415, "Unsupported media type.")
    data = await file.read(MAX_MEDIA_BYTES + 1)
    await file.close()
    if not data:
        raise HTTPException(400, "The uploaded file is empty.")
    if len(data) > MAX_MEDIA_BYTES:
        raise HTTPException(413, "Media upload exceeds the 100 MB limit.")
    kind, extension = media_info
    user_id = user["sub"]
    object_key = f"{user_id}/{uuid.uuid4().hex}{extension}"
    base, _ = _config()
    storage_headers = _headers(user)
    storage_headers.update({"Content-Type": content_type, "x-upsert": "false"})
    try:
        response = httpx.post(
            f"{base}/storage/v1/object/{BUCKET}/{quote(object_key, safe='/')}",
            headers=storage_headers, content=data, timeout=120,
        )
    except httpx.HTTPError as exc:
        raise HTTPException(503, "Private media storage is temporarily unavailable.") from exc
    if response.status_code >= 400:
        raise HTTPException(422, "Supabase Storage rejected the media upload.")
    record = {
        "user_id": user_id, "project_id": project_id, "character_id": character_id,
        "bucket_id": BUCKET, "object_key": object_key,
        "original_filename": (file.filename or "upload")[:255],
        "content_type": content_type, "size_bytes": len(data), "media_kind": kind,
    }
    try:
        rows = _rows(_request("POST", "/rest/v1/vel_media_assets", user,
            params={"select": "*"}, json=record, headers={"Prefer": "return=representation"}))
        if not rows:
            raise HTTPException(502, "Media metadata was not returned after upload.")
        return rows[0]
    except Exception:
        # Best-effort cleanup if metadata insert fails; object remains private regardless.
        try:
            httpx.delete(f"{base}/storage/v1/object/{BUCKET}/{quote(object_key, safe='/')}",
                         headers=_headers(user), timeout=30)
        except httpx.HTTPError:
            pass
        raise


@router.get("/media/{asset_id}/signed-url")
def signed_media_url(asset_id: str, expires_in: int = Query(default=300, ge=60, le=3600),
                     user: dict = Depends(get_current_user)):
    rows = _rows(_request("GET", "/rest/v1/vel_media_assets", user,
        params={"select": "bucket_id,object_key", "id": f"eq.{quote(asset_id, safe='')}", "limit": "1"}))
    if not rows:
        raise HTTPException(404, "Media asset not found.")
    asset = rows[0]
    if asset["bucket_id"] != BUCKET or not asset["object_key"].startswith(user["sub"] + "/"):
        raise HTTPException(403, "Media asset access denied.")
    result = _request("POST", f"/storage/v1/object/sign/{BUCKET}/{quote(asset['object_key'], safe='/')}",
        user, json={"expiresIn": expires_in})
    signed = result.get("signedURL") or result.get("signedUrl") if isinstance(result, dict) else None
    if not signed:
        raise HTTPException(502, "Supabase did not return a signed media URL.")
    base, _ = _config()
    return {"url": signed if signed.startswith("http") else base + "/storage/v1" + signed,
            "expires_in": expires_in}
