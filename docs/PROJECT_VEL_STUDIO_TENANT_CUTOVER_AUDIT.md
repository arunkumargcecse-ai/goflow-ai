# Project VEL Studio tenant-ownership cutover audit

## Purpose

This document is the implementation gate for moving Studio from the shared SQLite/local-filesystem model to Supabase Postgres and private object storage. It is intentionally additive: do not remove or weaken the existing API-key guard until the replacement routes and data migration are verified.

## Current state verified on 2026-12-29

- Render service `goflow-ai-2` is live on merge commit `1af8e29295df4d89e45a74ce2a902da352623d6c` (PR #70).
- `/api/v1/studio-cloud` is mounted separately and uses verified Supabase JWTs plus caller-token PostgREST requests.
- The cloud routes cover durable metadata for shot maps, analyses and render requests only.
- The legacy Studio router remains mounted behind the shared `GOFLOW_API_KEY` dependency.
- The migration `202612280001_project_vel_studio_owned_records.sql` is present in Git but has not been confirmed applied to the hosted database. Supabase migration/table inspection calls timed out even though project status reports ACTIVE_HEALTHY.
- Do not switch the frontend to cloud APIs or enable public multi-user Studio until the database migration and live RLS tests pass.

## Legacy persistence inventory

| Resource | Current storage | Required owner boundary |
|---|---|---|
| Generations | SQLite `studio_generations` | owner_id on create, get, poll and linked project/scene |
| Studio media | SQLite `studio_media` + shared local output files | owner_id on metadata and private object key per owner |
| Reference shot maps | SQLite `studio_reference_shot_maps` | owner_id plus same-owner reference asset, character and analysis |
| Character profiles | SQLite `studio_characters` | owner_id plus same-owner reference media |
| Reference analyses | Files under `studio_outputs/reference-analysis/{analysis_id}` | durable analysis row and owner-scoped frame objects |
| Studio renders | SQLite `studio_renders` | owner_id, source/output asset ownership, scoped status and cancellation |
| ComfyUI jobs | Remote prompt IDs and in-memory/local responses | durable owner-to-job mapping; never accept arbitrary prompt IDs |
| Root media | SQLite `media` + `uploads/` | owner_id and private object key |
| Root render jobs | SQLite `jobs` + `outputs/` | owner_id, same-owner source asset and worker-scoped updates |

## Route groups requiring migration

### Studio router (`/api/v1` prefix)

- Story planning and generation submission/status.
- Workflow catalogue/form/run.
- Voiceover creation.
- ComfyUI image/video upload, workflow submit, Wan Animate submit, status/history/queue and output import.
- Reference video inspect/analyze/frame retrieval.
- Reference shot-map create/read/build-prompts/export/submit.
- Character create/read/update and reference-media assignment.
- Studio media upload/list/read/download/delete and render creation/status/output.
- GPU budget/status/readiness endpoints.

### Root media/render router

- `POST /api/v1/media/upload`
- `POST /api/v1/jobs/render`
- `GET /api/v1/jobs/{job_id}`
- `GET /api/v1/jobs/{job_id}/quality`
- `GET /api/v1/jobs/{job_id}/output`

The root router currently uses a shared API key and SQLite tables `media` and `jobs`; its worker selects and updates jobs by global ID. It must be migrated with the Studio router, not overlooked.

## Required target model

1. Use Supabase Postgres as the durable source of truth for all user-owned resources.
2. Every resource row has a non-null `user_id`; derive it exclusively from the verified JWT subject, never from request JSON.
3. Add composite unique keys and foreign keys for every user-owned relationship (project, character, source asset, output asset, shot map, analysis and render).
4. Use private object storage. Object keys must be server-generated and namespaced by owner, for example `{user_id}/{resource_type}/{resource_id}/{opaque_filename}`.
5. Issue short-lived signed URLs only after an owner-scoped database lookup. Never expose local paths, raw bucket keys or public bucket URLs.
6. Worker messages carry immutable `owner_id`, resource ID and idempotency key. Worker status updates use owner-scoped DB operations; prompt IDs remain internal.
7. Keep GPU execution disabled unless a separately approved provider and spend limit are configured. This migration must not create paid infrastructure.

## Implementation sequence

1. **Schema**: extend the current Studio metadata migration to include missing durable tables for characters, generations, media assets and worker jobs, plus owner-safe relationships and indexes. Review compatibility with existing `vel_projects` and `vel_media_assets` before applying.
2. **Storage**: define private bucket policies and an upload/download service that validates MIME type, size, owner and resource association.
3. **Repository layer**: implement caller-JWT PostgREST helpers for each resource; do not use service-role credentials for user-facing CRUD.
4. **Route migration**: implement new JWT routes alongside legacy routes. Every read, write, delete, list, download, poll and cross-resource lookup must filter by owner. Return 404 for another user's resource.
5. **Worker isolation**: add durable job claiming with owner_id and lease/heartbeat semantics; ensure retries, cancellation and output registration preserve ownership. Never query ComfyUI by a user-supplied prompt ID.
6. **Compatibility**: migrate legacy records only when their owner can be reliably established. Do not assign ambiguous historical rows to an arbitrary account. Keep a read-only export/backup and report skipped rows.
7. **Frontend**: switch calls to JWT routes only after integration tests pass; remove the shared API-key dependency from migrated routes only after cutover.
8. **Retirement**: remove SQLite/local-file routes after production verification and an explicit retention/backup decision.

## Mandatory security and regression tests

- Anonymous request rejected; invalid, expired and wrong-audience JWT rejected.
- User A cannot list, read, update, delete, download, poll, cancel or render User B's resource.
- User A cannot attach User B's project, character, source asset, analysis, shot map or output asset.
- Forged `user_id` in request body is ignored; server JWT subject wins.
- Storage keys cannot be traversed or guessed to retrieve another user's object; signed URL issuance requires ownership.
- Job worker cannot update or return another owner's job/output; duplicate delivery is idempotent.
- ComfyUI prompt IDs and remote filenames are not exposed as authorization tokens.
- Legacy API-key routes remain operational during staged cutover and are not accidentally made public.
- Existing PR #69 pgTAP assertions and the PR #70 cloud-route unit tests remain green; add live Postgres/RLS integration coverage.

## Exit criteria

- Migration applied and visible in Supabase migration history.
- RLS tests executed against the hosted database and pass.
- All tenant-owned resources and object operations are owner-scoped.
- Cross-tenant tests pass for every route group.
- Worker and storage paths are durable and private.
- Frontend uses JWT-only owner-scoped endpoints.
- Production deployment and health checks verified without enabling paid GPU work.
