# ScholarBird Gemini Proxy Worker (Cloudflare Free Tier)

This Cloudflare Worker proxies all ScholarBird AI requests (`generateContent`, `streamGenerateContent?alt=sse`, multimodal flyer scanning, and webpage thumbnail lookup) to Google's Gemini Developer API Free Tier while keeping Firebase on the **Spark (Free)** plan.

## Security Guarantees
- Holds `GEMINI_API_KEY` solely in Cloudflare Worker Secrets (never embedded in Flutter client artifacts).
- Verifies Firebase ID tokens (`RS256` against Google's X.509 signing certificates) on every request.
- Verifies active Pro or Staff (`admin`/`moderator`) entitlement via Firestore REST API under Firestore Security Rules.
- Enforces strict CORS (`ALLOWED_ORIGINS`), payload limits (`64 KB` text / `4 MB` flyer images), model allowlists (`gemini-3.5-flash-lite`, `gemini-3.1-flash-lite`, `gemini-3.5-flash`, `gemini-3.8-flash`), and per-isolate sliding-window rate limits.

## 1. Local Development Proxy (Without Deploying)
From the repository root (reads `GEMINI_API_KEY` or `GOOGLE_API_KEY` from `.env`):
```bash
node backend/cloudflare/gemini-proxy-worker/local-proxy-server.js
```
Run Flutter Web with:
```bash
cd apps/web && flutter run -d chrome --dart-define=GEMINI_PROXY_URL=http://127.0.0.1:8787
```

## 2. Free Cloudflare Workers Deployment
1. Log in to your free Cloudflare account:
   ```bash
   cd backend/cloudflare/gemini-proxy-worker
   npx wrangler login
   ```
2. Upload your Gemini API key as an encrypted Worker secret (never paste keys into `wrangler.toml`):
   ```bash
   npx wrangler secret put GEMINI_API_KEY
   ```
3. Deploy to Cloudflare Workers Free Tier:
   ```bash
   npx wrangler deploy
   ```
   Copy the deployed URL shown in Wrangler output (e.g. `https://scholarbird-gemini-proxy.<your-subdomain>.workers.dev`).

## 3. Build Flutter Targets With the Deployed Worker URL
- **Web Release**:
  ```bash
  cd apps/web && flutter build web --release \
    --dart-define-from-file=../../config/env/production.json \
    --dart-define=GEMINI_PROXY_URL=https://scholarbird-gemini-proxy.<your-subdomain>.workers.dev
  ```
- **Android Release**:
  ```bash
  cd apps/mobile && flutter build apk --release \
    --dart-define-from-file=../../config/env/production.json \
    --dart-define=GEMINI_PROXY_URL=https://scholarbird-gemini-proxy.<your-subdomain>.workers.dev
  ```
- **Windows / Linux Desktop Release**:
  ```bash
  cd apps/desktop && flutter build windows --release \
    --dart-define-from-file=../../config/env/production.json \
    --dart-define=GEMINI_PROXY_URL=https://scholarbird-gemini-proxy.<your-subdomain>.workers.dev
  ```
  *(Use `flutter build linux --release` on a Linux host with `cmake` + GTK build dependencies installed.)*

## 4. Verify Worker Tests Locally
```bash
node --test backend/cloudflare/gemini-proxy-worker/security.test.js
```
