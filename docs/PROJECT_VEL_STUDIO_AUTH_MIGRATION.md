# Project VEL Studio authentication and ownership migration

## Status

This is an implementation plan, not a claim that Studio has already migrated to Supabase authentication. The current account API is JWT-authenticated, but the Creator Studio API is still protected by the legacy shared `X-Goflow-Key` header and stores Studio records and media in a shared SQLite database/local filesystem.

## Verified current state

- `backend/main.py` mounts `studio_router` with `Depends(require_api_key)`; `account_router` is mounted separately.
- `require_api_key` compares the request header to the server-side `GOFLOW_API_KEY`.
- `index.html` asks the user to paste a backend API key, sends `X-Goflow-Key` for legacy media calls, and its `studioApi()` helper also uses that key.
- The page already has a Supabase browser client, session handling, and a `cloud()` helper that sends the signed-in session's bearer token to `/api/v1/account`.
- `backend/supabase_auth.py` verifies asymmetric Supabase JWTs against JWKS, issuer, audience, expiry, and the authenticated role.
- `backend/account_routes.py` uses the caller's bearer token and public key for RLS-protected Supabase PostgREST and private Storage requests.
- `backend/studio_routes.py` uses SQLite tables for generations, media, shot maps, characters, and renders. The records do not currently carry a verified owner ID. Files are written to shared local directories.
- Studio routes also submit to a shared ComfyUI worker and use a shared GPU budget reservation mechanism.

## Security decision

**Do not replace the API-key dependency with a JWT dependency alone.** That would authenticate callers but would not establish ownership of existing or newly-created SQLite records, files, shot maps, render outputs, ComfyUI jobs, or shared GPU reservations. A caller who learned another record ID could still attempt an insecure direct-object reference unless every read, update, delete, download, and cross-record reference is owner-scoped.

Do not put `GOFLOW_API_KEY`, provider credentials, ComfyUI credentials, or a Supabase service-role/secret key in the browser.

## Required migration sequence

### 1. Define ownership and persistence

- Prefer moving Studio metadata and job state into Supabase Postgres tables with a non-null `user_id` foreign key to `auth.users(id)`.
- Enable RLS on every exposed table. Policies must scope SELECT/UPDATE/DELETE to `auth.uid() = user_id`; INSERT must require `user_id = auth.uid()`; UPDATE must include both `USING` and `WITH CHECK`.
- For cross-record references (project, character, source asset, shot map, generation, render), validate that every referenced row belongs to the same authenticated user. Do not rely only on a client-supplied ID.
- If any SQLite staging period is retained, add a verified owner column and enforce it in every query and mutation. Existing ownerless records must be quarantined or explicitly migrated; never assign them to the first user who requests them.

### 2. Isolate media and outputs

- Store uploads under a per-user object key, such as `<user-id>/<random-id>.<ext>`, in a private bucket.
- Store metadata with owner ID and bucket/object key. Issue short-lived signed URLs only after an RLS-scoped metadata lookup.
- Do not return raw filesystem paths or public object URLs.
- Render outputs, extracted frames, workflow exports, and intermediate assets must inherit the owner of their source job and remain private.
- Validate upload size, MIME type and file content; use generated filenames rather than trusting client paths.

### 3. Scope every Studio route

The current Studio router includes story planning, generation, workflow discovery/run, voiceovers, ComfyUI uploads/status/submission, reference-video inspection and analysis, shot maps, media listing/download, character profiles, renders, and Wan Animate submission/export.

For each route:
- Require `get_current_user` and use the verified `sub` as the sole owner identity.
- Scope record lookups and mutations by both record ID and owner ID.
- Return 404 for records not owned by the caller to avoid confirming their existence.
- Scope all file access and cleanup to an owner-specific directory/object prefix.
- For provider/worker jobs, persist an owner-to-provider-job mapping and check it before status, output, cancellation, or retry operations.
- Apply per-user rate limits, concurrency limits, storage quotas, and GPU budget reservations. A global budget cap should remain as a separate platform-wide ceiling.
- Ensure workflow catalogue/readiness endpoints disclose no secrets, host paths, or infrastructure internals.

### 4. Migrate the browser client

- Reuse the existing Supabase client and session lifecycle.
- Change the Studio request helper to obtain the current access token at request time and send `Authorization: Bearer <access_token>`; handle token refresh and signed-out state.
- Remove the API-key input, explanatory copy, and `X-Goflow-Key` header from Studio UI once all required endpoints are migrated.
- Keep legacy media endpoints on their existing key path only until they are separately migrated and tested. Do not silently send the shared key to JWT-only endpoints.
- Use a single API base configuration rather than hard-coded production URLs in multiple helpers.

### 5. Tests and rollout gates

Before removing the legacy Studio key dependency:
- Unit-test JWT rejection (missing, malformed, expired, wrong issuer/audience, non-authenticated role).
- Add two-user integration tests proving user A cannot read, modify, delete, download, or submit against user B's project, media, shot map, character, render, or provider job.
- Test cross-owner ID substitution for every foreign-key/reference field.
- Test storage signed URL denial, path traversal attempts, cleanup behavior, and expired URLs.
- Test that provider credentials and ComfyUI secrets never appear in API responses or browser assets.
- Test GPU budget isolation and global cap behavior.
- Run backend tests, frontend smoke tests, and staging verification with two independent accounts.
- Roll out behind a feature flag; keep the old API-key path only for explicitly identified legacy endpoints until migration is complete.

## Acceptance criteria

The migration is complete only when:
1. Every Studio resource and output has an authenticated owner.
2. Every route enforces ownership server-side, including downloads and worker polling.
3. Private media is isolated and signed access is user-scoped.
4. No shared API key is required or exposed by the Creator Studio browser.
5. Two-user isolation tests pass in CI and against staging.
6. GPU spending remains disabled unless a separately approved worker configuration and spend cap are active.

## Non-goals for this documentation change

This document does not change production routes, database schemas, RLS policies, frontend authentication, Render environment variables, GPU provisioning, or billing. Those changes require implementation and verification against the actual Supabase project and deployed environment.
