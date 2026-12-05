# Project VEL cloud account setup

The web app uses Supabase Auth in the browser and calls the FastAPI account API
with the user's access token. The API verifies that token and forwards the
same token to PostgREST and Supabase Storage, preserving user-scoped RLS.

## Required backend environment

Set these on the existing Render API service:

- `SUPABASE_URL=https://zaulvtwarrdfklqluabg.supabase.co`
- `SUPABASE_ANON_KEY=<the project's active publishable key>`

The key is public by design and is safe for browser/API client use. Never set
the service-role key in Vercel or browser configuration. JWT issuer and
audience default to `<SUPABASE_URL>/auth/v1` and `authenticated`.

## User-facing flow

1. Open the Project VEL app over HTTPS.
2. Create an account or sign in using Supabase Auth.
3. Save the current project to cloud or list projects on another device.
4. The API exposes project and character CRUD, generation-job create/list/read,
   private media upload, and short-lived signed media URLs.

Cloud project save currently stores the project name and the available
storyboard scene data. The legacy Creator Studio media/render endpoints remain
protected by the existing shared API key and local SQLite implementation;
they are not silently treated as multi-tenant cloud endpoints.

## Operational boundaries

- Supabase RLS and the caller's JWT authorize every row/object operation.
- No service-role credential is used by the account API.
- The storage bucket remains private; object keys are prefixed with the
  authenticated user's immutable JWT subject.
- The account media API currently accepts files up to 100 MB.
- Wan 2.2 execution remains disabled until a ComfyUI API-format workflow,
  custom nodes, model weights, and a separately approved GPU worker are ready.
- No GPU is provisioned or billed by this setup.
