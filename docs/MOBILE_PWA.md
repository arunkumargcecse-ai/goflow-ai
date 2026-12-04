# goflow.ai Mobile / PWA support

## Current implementation

The existing Creator Studio is a responsive single-page application. Its mobile layout already adapts the project, storyboard, visual editor, timeline, controls and media preview for narrow screens. This change adds the installable PWA shell:

- Web app manifest with standalone display mode, theme and app icon.
- Install prompt on browsers that support `beforeinstallprompt`.
- iOS/iPadOS metadata and manual Add to Home Screen guidance.
- Service worker with an offline app-shell cache.
- Mobile touch target, input sizing and safe-area refinements.

## Install

The site must be served over HTTPS (or localhost for development).

- **Android / Chrome:** open the site, use the Install app prompt or browser menu > Install app.
- **iPhone / iPad / Safari:** open the site, tap Share, then Add to Home Screen.
- **Laptop / desktop:** use the browser's install icon or menu when supported; otherwise use the normal website.

## Offline behaviour and privacy

The service worker caches only the application shell and app icon. It deliberately does not cache API requests, uploads, user data, job state, or generated media. Project drafts continue to use the existing browser-local storage and can be exported as JSON backups.

## Important current limitations

This PWA work does not itself make the application a public multi-user cloud product. The existing UI still asks for a backend URL and a shared API key, and drafts are saved only on the current device. Before public cloud launch, implement:

1. Supabase Auth with per-user authorization in the API and database row-level security.
2. Removal of the shared browser API key in favour of short-lived user JWTs.
3. Cross-device project, character and shot-map persistence in Postgres.
4. Private object storage and resumable uploads for large phone videos.
5. Job history, progress updates, cancellation and signed output downloads.
6. GPU provider lifecycle controls, hard spend limits and billing reconciliation.
7. Device testing on current Android Chrome and iOS Safari, including install, upload, resume and playback.

## Validation

CI checks the HTML and inline JavaScript, service-worker JavaScript syntax, manifest JSON, app icon and service-worker registration. This is static/CI validation, not a substitute for testing on physical mobile devices after deployment.
