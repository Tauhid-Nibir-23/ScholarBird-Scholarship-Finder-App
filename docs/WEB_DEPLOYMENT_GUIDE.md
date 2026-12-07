# ScholarBird — Web Production Deployment Guide

**Target:** `apps/web` -> `apps/web/build/web`  
**Hosting:** Firebase Hosting (`scholarbird-6b7f3`) configured in `firebase.json`.

---

## 1. Firebase Hosting & Caching Rules (`firebase.json`)

- **Output Root:** `"public": "apps/web/build/web"`
- **SPA Routing Fallback:** `"rewrites": [{ "source": "**", "destination": "/index.html" }]` ensures deep links (e.g., `/dashboard`, `/admin`, `/scholarships`) resolve to the Flutter Web bootstrap entrypoint without `404` errors.
- **Cache Control Strategy:**
  - `/index.html`, `/flutter_bootstrap.js`, `/flutter_service_worker.js`, `/manifest.json`, `/version.json`: `Cache-Control: no-cache, no-store, must-revalidate` so clients always pick up new deployments immediately without stale version mismatch.
  - `/assets/**`, `/canvaskit/**`, `*.wasm`, `*.otf`, `*.ttf`, `*.png`, `*.webp`: `Cache-Control: public, max-age=31536000, immutable` for aggressive CDN/browser reuse.
- **Security Headers:** `X-Content-Type-Options: nosniff`, `X-Frame-Options: SAMEORIGIN`, `Referrer-Policy: strict-origin-when-cross-origin`.
- **Asset Optimization:**
  - `apps/web/web/index.html` preconnects to `https://firestore.googleapis.com` and `https://identitytoolkit.googleapis.com`.
  - `apps/web/web/manifest.json` updated with `ScholarBird`, `#1D4ED8` theme, `#F8FAFC` background, and icon manifests (`icons/Icon-192.png`, `Icon-512.png`, maskable icons).
  - `flutter build web --release` tree-shakes `MaterialIcons-Regular.otf` (`98.8%` reduction to `20,156` bytes).

---

## 2. Local Verification Build

```bash
cd apps/web
flutter build web --release --dart-define-from-file=../../config/env/production.json
```
Optionally override Supabase endpoints if deploying a staging/custom environment:
```bash
flutter build web --release \
  --dart-define-from-file=../../config/env/production.json \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLIC_ANON_KEY
```

### Observed Build Result on Current Workstation
- `flutter build web --release --dart-define-from-file=../../config/env/production.json --no-pub` exited `0` (`54.1s` compile time, Wasm dry-run succeeded).
- Verified bundle output at `apps/web/build/web/`.

---

## 3. Deploying to Firebase Hosting (Manual Approval Only)

1. Preview on an isolated Firebase Hosting preview channel before going live:
   ```bash
   firebase hosting:channel:deploy pre-release --project scholarbird-6b7f3
   ```
2. Verify authentication, scholarship browsing, Web responsive layout, and browser console cleanly on the preview URL.
3. Promote to production live hosting only after explicit sign-off:
   ```bash
   firebase deploy --only hosting --project scholarbird-6b7f3
   ```
   Or trigger `.github/workflows/release.yml` with `confirm_production=DEPLOY_PRODUCTION` and `target=deploy-web-hosting`.
