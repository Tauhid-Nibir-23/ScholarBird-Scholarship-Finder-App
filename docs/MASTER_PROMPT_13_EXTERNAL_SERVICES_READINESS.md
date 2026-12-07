# ScholarBird — External Services Readiness, Staging Infrastructure & Preflight Guide

**Firebase Production Project:** `scholarbird-6b7f3`  
**Audit Date:** 2026-12-03  
**Overall External Readiness Status:** **PARTIAL / OPEN — Local Code, Rules, Indexes, Preflight Guard & Mock/Emulator Verification Complete; External Provisioning & Live Verification Pending Operator Setup**

---

## 1. External Services Status Matrix

| Service | Code / Policy Readiness | Live External Status | Remaining Manual Actions |
| --- | --- | --- | --- |
| **Firebase Auth & Firestore** | Rules (`rules_version = '2'`), `30` composite indexes, `1` `COLLECTION_GROUP` override, `8/8` Emulator tests pass | Pending deploy parity (`ISSUE-003`) | Deploy `firestore:rules` and `firestore:indexes` to target project (`scholarbird-staging` first, then `scholarbird-6b7f3`), wait for `READY` index state |
| **Firebase Cloud Functions (v2)** | `31` exports (`29` `onCall`, `2` `onRequest`), Node `20`, `17/17` security tests pass | **NOT DEPLOYED** (`ISSUE-003`) | Upgrade project to **Blaze Plan**, enable GCP APIs, set 5 secrets via `firebase functions:secrets:set`, grant `secretAccessor` IAM role, deploy functions |
| **Firebase Hosting (`apps/web`)** | Production Web release bundle compiles cleanly; CSP/HSTS/cache headers & SPA rewrite configured | **NOT DEPLOYED** | Build with environment `--dart-define-from-file` + deploy to preview/staging or live hosting channel |
| **Firebase Storage (`storage.rules`)** | Deny-all baseline (`allow read, write: if false;`) present; omitted from `firebase.json` intentionally | Disabled / N/A | Keep disabled unless bucket is provisioned in Console (private user files use Supabase `documents`) |
| **Supabase Storage (`documents`)** | `storage_policies.sql` + `4` Functions broker callables + client signed-URL flow complete (`ISSUE-002`) | **SQL POLICIES NOT APPLIED YET** | Create/verify private `documents` bucket, run `backend/supabase/storage_policies.sql` in SQL Editor, configure `SUPABASE_URL` & `SUPABASE_SERVICE_ROLE_KEY` |
| **SSLCommerz Gateway** | Session init, `sslcommerzIpn`, redirect callback, state machine, refund callable, UI checkout complete (`ISSUE-004`) | **BLOCKED (No Sandbox Credentials)** | Register SSLCommerz Sandbox Merchant (`Store ID`/`Store Password`), set `SSLCOMMERZ_IS_SANDBOX=true`, run 13 sandbox tests before live credentials |
| **Gemini AI (`aiGenerate`)** | Server proxy with Pro check, rate limits, `AbortSignal.timeout(25s)`, sanitized errors | Pending secret provisioning | Set `GEMINI_API_KEY` in GCP Secret Manager via `firebase functions:secrets:set GEMINI_API_KEY` |
| **IAM & Git Secret Hygiene** | `.gitignore`, ADC support (`firebase_config.py`), `scripts/secret_scan.py` active | **OPEN (`ISSUE-001`)** | Manually revoke exposed Admin SDK keys (`0a5297df90` / `e920279645`) in GCP IAM and purge local `backup-before-secret-cleanup` Git history |

---

## 2. Firebase Infrastructure, APIs, Billing & IAM Audit (`scholarbird-6b7f3`)

### 2.1 Billing Plan Requirement
- Cloud Functions v2 (`firebase-functions ^6.1.1`) deploys onto Cloud Run, Artifact Registry, Cloud Build, and Eventarc, and issues outbound HTTPS calls to Gemini, Supabase REST, and SSLCommerz.
- **Firebase Blaze (Pay-as-you-go) Plan** is **mandatory** for both Staging (if deploying real Functions) and Production Firebase projects.

### 2.2 Required Google Cloud / Firebase APIs
Verify enabled in Google Cloud Console (`gcloud services list --enabled --project <PROJECT_ID>`):
- `firebase.googleapis.com` & `firebasehosting.googleapis.com`
- `firestore.googleapis.com`
- `identitytoolkit.googleapis.com` (Firebase Auth)
- `cloudfunctions.googleapis.com`
- `run.googleapis.com`
- `cloudbuild.googleapis.com`
- `artifactregistry.googleapis.com`
- `secretmanager.googleapis.com`
- `eventarc.googleapis.com` & `pubsub.googleapis.com`

### 2.3 Required IAM Permissions
- **Functions Runtime Service Account (`<PROJECT_NUMBER>-compute@developer.gserviceaccount.com` or custom runtime SA):**
  - `roles/secretmanager.secretAccessor` (required for `GEMINI_API_KEY`, `SSLCOMMERZ_STORE_ID`, `SSLCOMMERZ_STORE_PASSWORD`, `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`)
  - `roles/datastore.user` (Firestore reads/writes from Admin SDK)
  - `roles/firebaseauth.admin` (custom claim synchronization & `revokeRefreshTokens`)
- **CI / Release Service Account (GitHub Actions `FIREBASE_SERVICE_ACCOUNT_*`):**
  - Least-privilege deploy permissions only (Firebase Hosting Admin / Cloud Functions Developer / Service Account User as needed per manual `release.yml`); **do not** store local static JSON keys inside the repo (`ISSUE-001`).

### 2.4 Required Secrets & Runtime Env Variables (Names Only)
- **GCP Secret Manager (`firebase functions:secrets:set <NAME>`):**
  - `GEMINI_API_KEY` (bound to `aiGenerate`)
  - `SSLCOMMERZ_STORE_ID` (bound to `createPaymentSession`, `sslcommerzIpn`, `processPaymentRefund`, `verifySslCommerzPayment`, `confirmAssistancePayment`, `confirmMentorBookingPayment`)
  - `SSLCOMMERZ_STORE_PASSWORD` (same payment endpoints)
  - `SUPABASE_URL` (bound to `createDocumentUploadUrl`, `finalizeDocumentUpload`, `getDocumentSignedDownloadUrl`, `deleteUserDocument`)
  - `SUPABASE_SERVICE_ROLE_KEY` (same private storage endpoints)
- **Non-Secret Runtime Env Params (`backend/firebase/functions/.env.<PROJECT_ID>` gitignored, or Cloud Run env vars):**
  - `ALLOW_DEMO_UPGRADES` (`false` in staging & production; `true` only in isolated dev)
  - `SSLCOMMERZ_IS_SANDBOX` (`true` in dev/staging; `false` only in verified live production)
  - `SSLCOMMERZ_CALLBACK_BASE_URL` (optional override; defaults to `https://us-central1-<PROJECT_ID>.cloudfunctions.net`)
  - `ADMIN_EMAILS` (comma-separated bootstrap admin allowlist)

---

## 3. Separate Staging vs Development vs Production Architecture

> [!WARNING]
> **Current Gap Identified in Audit:** Both [config/env/development.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/config/env/development.json) and [config/env/testing.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/config/env/testing.json) currently target `FIREBASE_PROJECT_ID: "scholarbird-6b7f3"` and the same `SUPABASE_URL`, while [.firebaserc](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/.firebaserc) only defines `"default": "scholarbird-6b7f3"`. Deploying `testing` code without creating an isolated staging project would overwrite live `scholarbird-6b7f3` resources.

| Dimension | Development (Local Emulator / Dev) | Staging (Dedicated Verification Project) | Production (`scholarbird-6b7f3`) |
| --- | --- | --- | --- |
| **Firebase Project ID** | Local Firebase Emulators (`singleProjectMode: true`, `127.0.0.1`) | Dedicated new Firebase project e.g. `scholarbird-staging` (`"staging"` alias in `.firebaserc`) | **`scholarbird-6b7f3`** (`"default"` alias) |
| **Flutter Env Config** | `config/env/development.json` (`APP_ENV=development`, `ENABLE_DEMO_FEATURES=true`) | [config/env/staging.example.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/config/env/staging.example.json) -> copy/configure `APP_ENV=staging`, `ENABLE_DEMO_FEATURES=false` | `config/env/production.json` (`APP_ENV=production`, `ENABLE_DEMO_FEATURES=false`) |
| **Functions Endpoints** | `http://127.0.0.1:5001/scholarbird-6b7f3/us-central1/...` | `https://us-central1-<STAGING_PROJECT_ID>.cloudfunctions.net/...` | `https://us-central1-scholarbird-6b7f3.cloudfunctions.net/...` |
| **Hosting URL** | `http://127.0.0.1:5000` | `https://<STAGING_PROJECT_ID>.web.app` | `https://scholarbird-6b7f3.web.app` |
| **Supabase Project** | Dedicated dev/sandbox Supabase project | Separate staging Supabase project (`documents` private + `storage_policies.sql` applied) | Production Supabase project (`documents` private + `storage_policies.sql` applied) |
| **SSLCommerz Mode** | Mocked HTTP (`security.test.js`) or Sandbox | **Official Sandbox** (`sandbox.sslcommerz.com`, `SSLCOMMERZ_IS_SANDBOX=true`) | **Live Gateway** (`securepay.sslcommerz.com`, `SSLCOMMERZ_IS_SANDBOX=false`) |
| **Demo Upgrades** | Optional (`ALLOW_DEMO_UPGRADES=true` local only) | **Disabled** (`ALLOW_DEMO_UPGRADES=false`) | **Disabled** (`ALLOW_DEMO_UPGRADES=false`) |

**Why a Separate Staging Firebase Project Is Required:** Firebase Hosting preview channels alone still point at production Firestore, production Auth users, production Cloud Functions secrets, and the shared Supabase project. Creating a dedicated `scholarbird-staging` Firebase project (plus a dedicated staging Supabase project and SSLCommerz Sandbox store) isolates staging tests 100% from production user data.

---

## 4. Deployment Preflight Tooling ([scripts/firebase_preflight.py](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/scripts/firebase_preflight.py))

Before **any** staging or production deploy, run the preflight checker (dry-run by default; never prints secret values; refuses staging deploys targeting `scholarbird-6b7f3`):

```powershell
# Staging dry-run preflight (fails safely until a non-production staging project is passed or aliased)
python scripts/firebase_preflight.py --env staging --project <STAGING_FIREBASE_PROJECT_ID> --preflight-only

# Production dry-run preflight (read-only checks + exact command preview)
python scripts/firebase_preflight.py --env production --preflight-only
```

Guarded deploy (only runs when `--deploy`, matching `--confirm-project <PROJECT_ID>`, AND interactive `DEPLOY <PROJECT_ID>` confirmation are all supplied):
```powershell
python scripts/firebase_preflight.py --env staging --project <STAGING_FIREBASE_PROJECT_ID> --deploy --confirm-project <STAGING_FIREBASE_PROJECT_ID>
```

---

## 5. Step-by-Step Operator Provisioning Sequence (External Manual Actions Required)

1. **Git & GCP IAM Security (`ISSUE-001`):**
   - Revoke leaked service-account keys (`0a5297df90` and `e920279645`) in GCP Console -> IAM -> Service Accounts.
   - Delete `backup-before-secret-cleanup` branch / rewrite history per [GIT_HISTORY_CLEANUP_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/GIT_HISTORY_CLEANUP_GUIDE.md).
2. **Create Staging Isolation Projects (Recommended Safe First Target):**
   - Create Firebase project `scholarbird-staging` (Blaze plan) -> register `"staging"` alias in `.firebaserc` via `firebase use --add` (leave `"default": "scholarbird-6b7f3"` untouched).
   - Create staging Supabase project -> create private `documents` bucket -> run [backend/supabase/storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql).
3. **Provision Staging Secrets & Deploy Staging:**
   - Run `firebase functions:secrets:set` for `GEMINI_API_KEY`, `SSLCOMMERZ_STORE_ID` (Sandbox), `SSLCOMMERZ_STORE_PASSWORD` (Sandbox), `SUPABASE_URL` (Staging), `SUPABASE_SERVICE_ROLE_KEY` (Staging).
   - Configure non-secret runtime flags (`ALLOW_DEMO_UPGRADES=false`, `SSLCOMMERZ_IS_SANDBOX=true`).
   - Run `python scripts/firebase_preflight.py --env staging --project <STAGING_ID> --deploy --confirm-project <STAGING_ID>`.
4. **Verify Staging End-to-End (`ISSUE-002`, `ISSUE-003`, `ISSUE-004`):**
   - Execute all 13 SSLCommerz Sandbox test cases ([PAYMENT_SANDBOX_TEST_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/PAYMENT_SANDBOX_TEST_GUIDE.md)).
   - Verify Supabase private upload, 120s signed download, owner deletion, and HTTP `401`/`403` anonymous denial.
   - Verify Firestore Rules & all 30 composite indexes (`READY`).
5. **Production Rollout (`scholarbird-6b7f3`, Only on Explicit Approval):**
   - Apply [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql) on Production Supabase.
   - Provision dedicated Production secrets (Live SSLCommerz credentials, Production Supabase `service_role`, Production Gemini key) + `ALLOW_DEMO_UPGRADES=false`, `SSLCOMMERZ_IS_SANDBOX=false`.
   - Deploy `firestore:rules`, `firestore:indexes`, `functions`, and Hosting release web bundle; configure Android upload keystore (`ISSUE-007`) and Windows CI build (`ISSUE-006`).
