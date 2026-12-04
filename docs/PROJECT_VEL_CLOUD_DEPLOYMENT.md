# Project VEL cloud-first deployment plan

## Decision

Use a mobile-first responsive web app/PWA with a separately hosted API and an on-demand GPU worker. Do not make a user's phone or laptop perform AI inference.

## Target topology

- **Web app:** static frontend hosting (Vercel is the preferred first deployment target).
- **API/orchestrator:** Dockerized FastAPI service (Render is the preferred first low-ops target).
- **Database and identity:** Supabase Postgres + Supabase Auth. The current SQLite database is suitable only for a single-instance development/staging deployment; migrate before multi-instance or public multi-user launch.
- **Media:** private object storage (Cloudflare R2 or Supabase Storage) with short-lived signed upload/download URLs. Do not use the API container filesystem as the permanent media store.
- **GPU worker:** RunPod on-demand GPU Pod running ComfyUI and the pinned Wan 2.2 Animate workflow, with persistent network storage for model weights. Start/stop the Pod through a trusted backend control plane; never expose provider credentials or ComfyUI directly to browsers.
- **Render/assembly:** FFmpeg in a CPU worker or GPU worker, depending on measured throughput and cost.

These are recommended deployment targets, not provisioned services. No cloud account, domain, GPU Pod, paid storage, or billing resource is created by this repository change.

## GPU sizing and cost controls

Start by validating a 48 GB VRAM class GPU against the exact Wan 2.2 Animate workflow and required custom nodes. Treat this as a test target, not a guaranteed minimum or a guaranteed successful render. Benchmark a 5-second output before selecting a long-term instance.

The existing `gpu_budget.py` module reserves an estimated maximum-runtime amount for remote ComfyUI submissions. It is not connected to a provider invoice or Pod lifecycle and cannot stop a cloud instance. Before public use, implement provider-side start/stop, maximum wall-clock runtime, idle shutdown, provider billing reconciliation, and a hard monthly spend cap. The worker must remain off unless a job is accepted.

## Mobile and public-user requirements

The current `index.html` is a responsive local-first production planner. Its own copy explicitly says connected AI generation and rendering are not enabled. Mobile CSS exists, but a complete installable PWA, cloud project persistence, user sign-in, per-user authorization, resumable direct uploads, job notifications, and secure video delivery still need implementation.

Before public multi-user launch:
1. Add Supabase Auth and enforce per-user ownership on every project, character, media, job, and output.
2. Replace the shared `GOFLOW_API_KEY` browser-access pattern with short-lived user access tokens verified by the API. Never ship a service-role key, provider token, or shared API key in frontend code.
3. Move durable media to private object storage and use signed URLs.
4. Move job state and GPU reservations from SQLite to Postgres; make queue claims safe across multiple API instances.
5. Add PWA manifest, icons, service worker/update strategy, and mobile upload/resume UX.
6. Add provider-managed GPU lifecycle and cost reconciliation.
7. Run a real Wan Animate 5-second test, then a 60-second multi-shot benchmark, before declaring generation production-ready.

## Current container foundation

`backend/Dockerfile` packages the full FastAPI runtime modules and workflow manifests. It runs as a non-root user, includes FFmpeg, stores mutable data under `/var/data`, and exposes `/health` for platform health checks. Mount a persistent volume at `/var/data` for single-instance staging only.

## Deployment sequence

1. Build and test the container in CI.
2. Deploy the API as a single-instance staging service with a persistent volume and HTTPS.
3. Deploy the existing frontend as a static site and configure its API origin only after a proper user-authentication flow exists.
4. Provision a GPU worker only after the cloud account, region, hourly rate, and maximum spend are explicitly approved.
5. Validate ComfyUI `/system_stats`, `/object_info`, API-format workflow, models, custom nodes, upload, job completion, and output retrieval.
6. Add Supabase Auth/Postgres and object storage before inviting external users.

**No paid resources are required to complete the container and CI foundation.**
