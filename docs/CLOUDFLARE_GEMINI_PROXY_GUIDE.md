# ScholarBird — Cloudflare Workers Gemini Proxy Setup & Operations Guide

This guide explains how ScholarBird runs Gemini Developer API AI features (AI Chat, AI Scholarship Recommendations, SOP Writer, Profile Analyzer) securely on the **Firebase Spark (free)** plan **without Firebase Blaze, Firebase AI Logic, Vertex AI, or Cloud Functions deployment**.

---

## Architecture Overview

1. **Flutter Client (`Mobile`, `Web`, `Windows`, `Linux`, `macOS`)**
   - Uses `CloudAiRepository` (`packages/data/lib/repositories/cloud_ai_repository.dart`).
   - Obtains the current user's Firebase ID token (`authRepository.getIdToken()`, including REST refresh support on Linux desktop via `LinuxFirebaseRestAdapter`).
   - Sends `POST` requests (including SSE streaming with `"stream": true` and `Accept: text/event-stream`) to `GEMINI_PROXY_URL` with `Authorization: Bearer <firebase_id_token>`.
   - **Zero client-side secrets:** Release builds NEVER bundle `GEMINI_API_KEY` and NEVER fall back to client keys or the unavailable Firebase `aiGenerate` callable.

2. **Cloudflare Worker (`backend/cloudflare/gemini-proxy-worker/`)**
   - Verifies the Firebase ID token signature (`RS256`) and claims (`kid`, `iss`, `aud`, `exp`, `iat`, `auth_time`, `sub`) against Google's official signing certificates:
     `https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com`
   - Caches Google signing certificates strictly using HTTP `Cache-Control: max-age` minus `Age` (or `Expires`).
   - Verifies Pro/Staff entitlement directly via **Firestore REST API** using the caller's own verified Firebase ID token (`GET .../projects/scholarbird-6b7f3/databases/(default)/documents/users/{uid}`), failing closed on missing docs, denied reads, `suspended`/`isBanned`, or expired/non-Pro status — requiring **no GCP Service Account private key**.
   - Calls Google Gemini Developer API (`generativelanguage.googleapis.com`) using server-side `x-goog-api-key` from the Worker secret `GEMINI_API_KEY`.

---

## 1. Prerequisites

- A free Cloudflare account and Node.js 18+.
- Wrangler CLI authenticated locally:
  ```bash
  npx wrangler login
  ```
- Your Google AI Studio Gemini Developer API key (`GEMINI_API_KEY`).

---

## 2. Configure & Deploy the Cloudflare Worker

From `backend/cloudflare/gemini-proxy-worker/`:

1. Run the local security & unit test suite first:
   ```bash
   node --test security.test.js
   ```

2. Provision your Gemini API key as an encrypted Cloudflare secret (**never** put it in `wrangler.toml`, `.env`, or Dart defines for release):
   ```bash
   npx wrangler secret put GEMINI_API_KEY
   ```

3. Verify `wrangler.toml` `[vars]`:
   ```toml
   FIREBASE_PROJECT_ID = "scholarbird-6b7f3"
   GEMINI_MODEL = "gemini-3.8-flash"
   GEMINI_FALLBACK_MODELS = "gemini-3.8-flash-lite"
   ALLOWED_ORIGINS = "https://scholarbird-6b7f3.web.app,https://scholarbird-6b7f3.firebaseapp.com"
   ALLOW_LOCALHOST_ORIGINS = "false"
   REQUIRE_PRO_ENTITLEMENT = "true"
   ```
   - Update `ALLOWED_ORIGINS` if you add a custom Web domain. Keep `ALLOW_LOCALHOST_ORIGINS = "false"` in production.

4. Deploy the production Worker (only when production release is approved):
   ```bash
   npx wrangler deploy
   ```
   Wrangler outputs your Worker HTTPS endpoint URL, e.g.:
   `https://scholarbird-gemini-proxy.<your-subdomain>.workers.dev`

### Isolated Staging Deployment (`--env staging`)

Use the isolated `[env.staging]` Worker (`scholarbird-gemini-proxy-staging`) in `wrangler.toml` so staging secrets and vars never touch production (`scholarbird-gemini-proxy`):

1. Replace `ALLOWED_ORIGINS` under `[env.staging.vars]` in `backend/cloudflare/gemini-proxy-worker/wrangler.toml` with your exact staging Web origin (for example, your Firebase Hosting preview channel URL `https://scholarbird-6b7f3--staging-<hash>.web.app` or a separate staging Firebase Hosting domain — never `"*"`). If using a separate staging Firebase project, also update `FIREBASE_PROJECT_ID` under `[env.staging.vars]`.
2. Authenticate and set the independent staging secret:
   ```bash
   npx wrangler login
   npx wrangler secret put GEMINI_API_KEY --env staging
   ```
3. Deploy only the staging Worker:
   ```bash
   npx wrangler deploy --env staging
   ```
4. Build an isolated Flutter staging client without editing `config/env/production.json`:
   ```bash
   cd apps/web
   flutter build web --release \
     --dart-define-from-file=../../config/env/testing.json \
     --dart-define=APP_ENV=staging \
     --dart-define=GEMINI_PROXY_URL=https://scholarbird-gemini-proxy-staging.<your-subdomain>.workers.dev
   ```

---

## 3. Configure `GEMINI_PROXY_URL` in ScholarBird Builds

### Release Builds (Web, Mobile, Desktop)

Set `"GEMINI_PROXY_URL"` in `config/env/production.json` (the proxy URL itself is public, **never** add `GEMINI_API_KEY` there), or pass `--dart-define`:

```bash
# Web release build
cd apps/web
flutter build web --release --dart-define-from-file=../../config/env/production.json

# Or explicit --dart-define
flutter build web --release --dart-define=APP_ENV=production --dart-define=GEMINI_PROXY_URL=https://scholarbird-gemini-proxy.<your-subdomain>.workers.dev
```

```bash
# Android / iOS / Desktop release builds
flutter build apk --release --dart-define-from-file=../../config/env/production.json
flutter build windows --release --dart-define-from-file=../../config/env/production.json
```

### Local Development

You have two local development options (never used in `kReleaseMode`):

1. **Test against local Wrangler dev server (`http://localhost:8787`):**
   ```bash
   cd backend/cloudflare/gemini-proxy-worker
   npx wrangler dev --var ALLOW_LOCALHOST_ORIGINS:true
   ```
   Run Flutter in debug mode with `--dart-define=GEMINI_PROXY_URL=http://localhost:8787`.

2. **Direct debug-only Gemini Developer API key (non-release builds only):**
   ```bash
   flutter run -d chrome --dart-define=GEMINI_API_KEY=<YOUR_DEV_KEY>
   ```

---

## 4. Security, Free-Tier Limits & Rollback

### Free-Tier & Spark Limitations

- **Cloudflare Workers Free Plan:** Typically 100,000 requests/day with 10 ms CPU time per invocation (streaming I/O wait does not count against CPU limits).
- **Per-Isolate Rate Limiting:** The Worker applies an in-memory per-isolate limit (default 20 requests/minute per UID + IP). For strict global cross-POP enforcement under sustained traffic, bind a Cloudflare Durable Object or Rate Limiting binding later.
- **Gemini Developer API Free Tier:** Subject to Google AI Studio RPM/RPD quotas (`HTTP 429` if exceeded). Model fallback only triggers on model-availability/compatibility errors (`404` / retired model errors), never masking `401`, `403`, or `429`.

### Rollback

- **Disable AI proxy immediately:**
  ```bash
  cd backend/cloudflare/gemini-proxy-worker
  npx wrangler delete
  ```
- **Rotate compromised Gemini key:** Generate a new key in Google AI Studio, run `npx wrangler secret put GEMINI_API_KEY`, and revoke the old key in Google AI Studio.
- **Revert client builds:** Rebuild with `"GEMINI_PROXY_URL": ""` in `config/env/production.json`; release builds will cleanly report that the AI proxy is unconfigured rather than exposing keys or probing unavailable Cloud Functions.
