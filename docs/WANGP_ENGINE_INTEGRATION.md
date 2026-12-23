# Project VEL — WanGP Engine Integration Design

Status: implementation design approved; runtime activation is gated on licence scope, GPU worker provisioning, and end-to-end tests.

## Upstream source

- Official repository: https://github.com/deepbeepmeep/WanGP
- Pinned source revision reviewed: `57dacc42903f0e7e7bff46c771edf6f232d5a801` (2026-12-21)
- Local review archive: `WanGP-main.zip`, matching the pinned revision.
- API contract: upstream `docs/API.md`, specifically `shared.api.init()`, `WanGPSession.submit_task()`, `SessionJob.events`, `SessionJob.result()`, `SessionJob.cancel()`, and model metadata/schema methods.
- Production workflow reference: upstream `docs/SHOWRUNNER.md`.

Do not vendor or fork the WanGP source into this repository. Treat it as a separately installed, version-pinned GPU runtime.

## Decision

Adopt WanGP as the preferred candidate GPU inference runtime for Project VEL, while retaining the existing ComfyUI adapter as a second/compatibility provider. Keep the current Vercel frontend, FastAPI control plane, Supabase authentication/database/private storage, project and character records, and FFmpeg final assembly.

WanGP's API is a Python in-process API, not a documented remote HTTP API. Therefore, Project VEL must use a small, separately deployed worker bridge that imports WanGP's `shared.api` inside the GPU worker. Do not make the Render web service import PyTorch, CUDA, or WanGP.

## Target architecture

1. **Vercel Studio** — brief, storyboard, shot board, character references, take review, timeline, export.
2. **Render FastAPI control plane** — Supabase JWT authentication, tenant-scoped project/character/job APIs, validation, policy checks, job dispatch, status aggregation.
3. **GPU worker bridge** — private network endpoint on an on-demand GPU host; pinned WanGP checkout and isolated Python environment; one persistent `WanGPSession` per worker process; bounded concurrency (start at one active GPU job).
4. **Supabase** — private input/output assets and durable job state. Use short-lived signed URLs or authenticated transfer; never expose worker filesystem paths.
5. **FFmpeg post-production** — shot concatenation, audio mix, subtitles, aspect-ratio exports and final MP4 validation.

The worker must not be internet-public. Authenticate control-plane requests with a dedicated rotating worker secret or mTLS, validate job IDs and payload size, and restrict callback/download URLs to configured hosts. User identity is established by the control plane; never trust a worker-supplied user ID.

## Provider contract and job lifecycle

Map the existing `GenerationRequest` to WanGP settings through an explicit, versioned mapping:

- `prompt` → WanGP `prompt`
- `duration_seconds` → validated frame count and FPS (do not assume a fixed frame rate)
- `aspect_ratio` → a supported resolution selected from the chosen model schema
- `seed` → seed when supported by the selected model
- `metadata.model_type` → allow-listed WanGP model ID; never accept arbitrary model IDs from the browser
- `reference_media_ids` → resolve to tenant-owned media and transfer to worker input storage

Before queueing, query WanGP model definitions/schema/availability and reject unsupported settings with a clear error. Never infer arbitrary UI settings from model names.

Lifecycle:
1. Control plane validates JWT, project ownership, media ownership, model allow-list, quotas and estimated GPU cost.
2. Persist job as `queued` in Supabase before dispatch.
3. Worker downloads only signed, short-lived inputs, submits through `WanGPSession.submit_task()`, and emits structured progress/preview events.
4. Control plane updates progress/status and supports cancellation through `SessionJob.cancel()`.
5. Worker returns generated artifacts through authenticated upload; control plane stores them in the private Supabase bucket and records metadata.
6. FFmpeg assembles approved takes; creator review remains required before final export.
7. Retry only idempotent stages. Record worker/runtime/model versions and failure details without storing secrets.

The current local SQLite generation record is not the production source of truth for multi-tenant jobs. Use the existing Supabase generation-job table and authenticated account APIs.

## Showrunner capabilities to adapt (not copy)

Use Showrunner as a product/workflow reference for:
- Brief → outline → sequences → storyboard/shot list.
- Persistent cast/character reference images and recurring location references.
- Draft/low-resolution takes before final-quality rendering.
- Per-shot prompt/model/seed/reference editing and take comparison.
- Human approval, reshoot, and undo/revision history.
- Timeline, soundtrack, subtitles, chapter cards, and final assembly.
- Deep review / technical and script-to-output QA.

Project VEL remains its own product and UI. Implement these capabilities incrementally in our existing Studio; do not embed or white-label WanGP's interface.

## Deployment and hardware

- Keep Render as the lightweight control plane only.
- Deploy the GPU worker separately on an on-demand CUDA host with persistent model/cache storage.
- Start with one worker and one concurrent render. Scale only after queue metrics and cost controls are proven.
- Perform hardware capability detection before downloading models. Select model variants based on actual VRAM/RAM and model metadata; do not promise that every WanGP model runs on low-end hardware.
- The user's current laptop (Ryzen 3 7320U, 8 GB system RAM, integrated Radeon graphics) is not a suitable target for WanGP video inference. It remains a browser/control device.
- Do not download multi-GB weights during CI or Render deploys.
- Keep GPU provisioning and model downloads disabled until a provider, instance type, hourly rate, hard shutdown policy, and total spending cap are explicitly configured.

## Licence and attribution gate

The reviewed WanGP Community License 2.0 permits private/internal use and free, non-monetized integrations subject to its terms and required disclosure. It restricts paid hosted/API/SaaS access, white-labelling, embedding in a paid product/service, and exposing WanGP as a paid feature without a separate written commercial/reseller licence.

Therefore:
- Use WanGP for private/internal evaluation and development only until the intended Project VEL distribution and monetization model is cleared in writing.
- Do not expose WanGP-backed generation as a paid feature or monetized hosted service without written permission from the licensor.
- Any free public integration must satisfy the licence's disclosure and notice requirements.
- Preserve the upstream licence and third-party notices if any WanGP code or bundle is redistributed. This design does not copy upstream implementation code.
- Audit each selected model, LoRA, dataset, custom node, and dependency independently; WanGP's licence does not grant rights to third-party weights/assets.
- No endorsement or affiliation with the WanGP author is implied.

Commercial licensing contact listed by upstream: deepbeepmeep@yahoo.com.

## Rollout gates

### Gate 1 — control-plane design
- [x] Pin and review official upstream revision and API contract.
- [x] Select isolated worker architecture; keep Render CPU-only.
- [x] Define tenant-safe asset transfer and job lifecycle.
- [x] Record licensing and monetization restrictions.
- [ ] Implement and test worker bridge in an isolated branch.
- [ ] Add provider selection, model discovery, progress, cancellation and artifact upload tests.

### Gate 2 — private GPU validation
- [ ] Confirm licence scope for the planned private evaluation.
- [ ] Select GPU provider and enforce a hard budget/auto-shutdown.
- [ ] Install pinned WanGP revision and verify CUDA, storage and model availability.
- [ ] Run one low-resolution image-to-video or text-to-video smoke test.
- [ ] Verify output upload, retrieval, cancellation, retries and cleanup.

### Gate 3 — Studio workflow
- [ ] Build persistent cast/location reference library.
- [ ] Build sequence/shot planning and draft/final takes.
- [ ] Add take review, reshoot, version history and timeline assembly.
- [ ] Add automated output QA and user-visible generation provenance.
- [ ] Complete mobile/desktop and multi-tenant isolation tests.

### Gate 4 — public release
- [ ] Obtain written commercial permission if any paid/hosted/API/embedded use falls within Restricted Commercialization.
- [ ] Complete third-party model/weights/custom-node licence audit.
- [ ] Publish required WanGP and third-party notices/disclosures.
- [ ] Enable public generation only after security, abuse controls, quotas, billing and reliability tests pass.

## Explicit non-goals

- Do not replace FastAPI, Supabase, Vercel, or FFmpeg.
- Do not run WanGP on Render's free CPU service.
- Do not import WanGP's full source tree or UI into Project VEL.
- Do not activate paid GPU resources or download model weights automatically.
- Do not mark a generation successful until an artifact is uploaded, validated, and retrievable.
