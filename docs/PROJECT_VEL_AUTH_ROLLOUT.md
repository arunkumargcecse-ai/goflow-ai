# Project VEL — Supabase authentication rollout

## Verified token contract

The backend authentication helper in `supabase_auth.py` validates Supabase
access tokens using the project's JWKS endpoint. It enforces signature,
allowed asymmetric algorithms, issuer, audience, expiry, issued-at, subject,
and the authenticated Postgres role. It fails closed if Supabase is not
configured. It deliberately does not trust user-editable user metadata.

Backend configuration:
- `SUPABASE_URL`: project URL
- `SUPABASE_JWT_ISSUER`: optional; defaults to `<SUPABASE_URL>/auth/v1`
- `SUPABASE_JWT_AUDIENCE`: optional; defaults to `authenticated`

Do not put service-role or secret keys in the browser or repository.

## Integration boundary

This commit adds and tests the verifier only. Existing media and Studio routes
still use the legacy shared API key / local SQLite paths and must not be
considered multi-user safe. Do not expose those routes publicly as a
multi-tenant product until each route derives ownership from
`get_current_user`, persists through RLS-protected Supabase tables, and has
cross-user authorization tests.

The next integration step is to add authenticated project/character/job APIs
and private Storage operations using the caller's bearer token and publishable
API key, relying on existing RLS policies. No service-role key is required for
user-owned CRUD or uploads.
