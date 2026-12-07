# ScholarBird — Firebase Staging Verification & Controlled Deployment Guide

**Target Firebase Project:** `scholarbird-6b7f3`  
**Audience:** Release Engineer / Backend Owner  
**Policy:** Follow in order. Never commit `.env`, service-account JSON keys, or secret values into the repository.

---

## 1. Pre-Deployment Prerequisites

1. **Resolve Prerequisite P0 Controls First:**
   - **Credential Hygiene (`ISSUE-001`):** Complete GCP IAM key revocation (`0a5297df90` / `e920279645`) and Git history cleanup per [CREDENTIAL_ROTATION_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/CREDENTIAL_ROTATION_GUIDE.md). Authenticate CLI sessions via `firebase login` and Application Default Credentials (`gcloud auth application-default login`) instead of static key files.
   - **Private Document Storage (`ISSUE-002`):** Apply [backend/supabase/storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql) in the live Supabase SQL Editor per [SUPABASE_PRIVATE_STORAGE_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/SUPABASE_PRIVATE_STORAGE_GUIDE.md).
2. **Local CLI Versions:**
   - Node.js `20.x` (matches `backend/firebase/functions/package.json` `engines.node`)
   - Firebase CLI (`firebase --version`, verified `15.25.0`)
   - Java `21` (`$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"` on Windows dev machines)
   - Flutter `3.44.x` stable

---

## 2. Step 1 — Run Full Local Emulator Verification (Required Gate)

Verify rules, callables, and hosting locally before touching `scholarbird-6b7f3`:

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"

# Install rules test SDK cleanly in backend/firebase without modifying functions/package.json lock
npm --prefix backend/firebase install --no-save @firebase/rules-unit-testing firebase

# Ensure functions dependencies are present locally
npm --prefix backend/firebase/functions ci

# Run Firestore Rules Emulator suite against backend/firebase/firestore.rules
firebase emulators:exec --project scholarbird-6b7f3 --only firestore "node --test backend/firebase/firestore.rules.test.js"

# Run Cloud Functions mocked security unit suite
node --test backend/firebase/functions/security.test.js
```

Expected: Zero failures on both `firestore.rules.test.js` and `security.test.js`.

---

## 3. Step 2 — Provision Cloud Functions Secrets & Runtime Configuration

Set all 5 `defineSecret` values in GCP Secret Manager via Firebase CLI (values are prompted interactively and never written to Git):

```bash
firebase use scholarbird-6b7f3

firebase functions:secrets:set GEMINI_API_KEY
firebase functions:secrets:set SSLCOMMERZ_STORE_ID
firebase functions:secrets:set SSLCOMMERZ_STORE_PASSWORD
firebase functions:secrets:set SUPABASE_URL
firebase functions:secrets:set SUPABASE_SERVICE_ROLE_KEY
```

Verify non-secret Functions runtime parameters before deploy (using `backend/firebase/functions/.env.scholarbird-6b7f3` gitignored locally or Cloud Run / GCP Console environment variables):

- `ALLOW_DEMO_UPGRADES=false` *(must remain `false` in production)*
- `SSLCOMMERZ_IS_SANDBOX=false` *(set `true` only during isolated sandbox merchant QA)*
- `ADMIN_EMAILS=<comma-separated verified admin emails>`

Confirm `firebase.json` still sets `"disallowLegacyRuntimeConfig": true`. Verify no secret leaked into tracked/untracked workspace files:

```bash
python scripts/secret_scan.py --include-history --fail-on-worktree
```

---

## 4. Step 3 — Controlled Production Rollout Sequence (On Explicit Approval Only)

Deploy targets **in strict dependency order** so indexes and rules protect data before new callables or web clients serve traffic:

### 4.1 Deploy Firestore Security Rules
```bash
firebase deploy --project scholarbird-6b7f3 --only firestore:rules
```
*Rollback:* Re-deploy previous known-good rules commit from Git (`git checkout <prev-sha> -- backend/firebase/firestore.rules && firebase deploy --only firestore:rules`) or use Firebase Console -> Firestore -> Rules -> Version History.

### 4.2 Deploy Firestore Composite Indexes & Collection-Group Overrides
```bash
firebase deploy --project scholarbird-6b7f3 --only firestore:indexes
```
Monitor build progress until every index state is **`READY`** in Firebase Console -> Firestore -> Indexes (newly added indexes like `applications (status, lastUpdated)`, `mentor_bookings (mentorId, createdAt)`, `activity_logs`, `support_tickets`, `content_reports`, and `members.uid` collection-group override take a few minutes to backfill).

### 4.3 Deploy Cloud Functions (26 v2 Callables)
Ensure dependencies are installed cleanly inside `backend/firebase/functions`:
```bash
npm --prefix backend/firebase/functions ci
firebase deploy --project scholarbird-6b7f3 --only functions
```
Verify secret bindings are granted to Cloud Run / Functions service accounts if Firebase CLI prompts during first deploy.

### 4.4 Build & Deploy Production Web Hosting
```bash
cd apps/web
flutter build web --release --dart-define-from-file=../../config/env/production.json
cd ../..
firebase deploy --project scholarbird-6b7f3 --only hosting
```
*(Optional safer preview before promoting Hosting to live channel: run `firebase hosting:channel:deploy staging --project scholarbird-6b7f3` first, validate UI/CSP/API calls on the preview URL, then deploy live.)*

---

## 5. Step 4 — Post-Deploy Live Smoke Checklist (Required Before Closing `ISSUE-003`)

1. Unauthenticated read on `users/*` and `applications/*` returns `PERMISSION_DENIED`.
2. Suspended user attempting `startScholarshipTracking` or `aiGenerate` receives `permission-denied`.
3. `grantPremiumDemo` rejects requests with `failed-precondition` (`ALLOW_DEMO_UPGRADES=false`).
4. Moderator and Student clients run queries requiring the new composite indexes (`mentor_bookings`, `mentor_reviews`, `applications`, `activity_logs`, `support_tickets`, `content_reports`, and `collectionGroup('members')`) without `failed-precondition: The query requires an index`.
5. Private document upload (`createDocumentUploadUrl` -> signed `PUT` -> `finalizeDocumentUpload` -> `getDocumentSignedDownloadUrl`) succeeds while unauthenticated anonymous URL download returns HTTP `401`/`403` (`ISSUE-002`).
6. Gemini AI Advisor responds via `aiGenerate` without bundling any key in `apps/web/build/web`.

Only after all 6 live smoke checks and the live Firestore Rules Emulator run succeed may `ISSUE-003` in [SCHOLARBIRD_MASTER_ISSUE_TRACKER.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/SCHOLARBIRD_MASTER_ISSUE_TRACKER.md) be updated to **RESOLVED**.
