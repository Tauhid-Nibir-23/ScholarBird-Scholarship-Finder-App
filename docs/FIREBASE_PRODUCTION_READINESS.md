# ScholarBird — Firebase Production Readiness Report (`ISSUE-003`)

**Project ID:** `scholarbird-6b7f3`  
**Audit & Hardening Date:** 2026-12-02  
**Status:** **PARTIAL / OPEN — Rules Emulator Verified (`8/8` Pass), Indexes & Functions Hardened & Tested; Production Deployment & Secret Provisioning Pending Operator Execution**

---

## 1. Executive Summary

Master Prompts 10 and 10.1 completed a full production-readiness audit, hardening pass, and live Firestore Rules Emulator verification across ScholarBird's Firebase configuration ([firebase.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/firebase.json), [.firebaserc](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/.firebaserc)), Cloud Firestore security rules ([firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules)), composite indexes and field overrides ([firestore.indexes.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.indexes.json)), Cloud Functions ([index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js)), Firebase Storage baseline rules ([storage.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/storage.rules)), and automated verification suites.

No live production deployment, secret mutation, or database overwrite was executed automatically. `ISSUE-003` has passed local **Firestore Rules Emulator verification (`8 / 8`)** and all automated unit/contract checks, and remains **PARTIAL / OPEN** solely pending operator secret provisioning (`firebase functions:secrets:set`), live deployment (`firebase deploy`), and post-deploy smoke verification on `scholarbird-6b7f3`.

---

## 2. Configuration & Architecture Inventory

| Component | Source File | Current Production Configuration |
| --- | --- | --- |
| Target Project | [.firebaserc](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/.firebaserc) | `projects.default = "scholarbird-6b7f3"` (separate `"staging"` Firebase project alias recommended via `firebase use --add` + [staging.example.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/config/env/staging.example.json); isolated emulator testing added). |
| Firebase CLI Manifest | [firebase.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/firebase.json) | `firestore` (`nam5`), `hosting` (`apps/web/build/web` + CSP/HSTS/cache headers + `/index.html` rewrite), `functions` (`backend/firebase/functions`, `codebase: "default"`, `disallowLegacyRuntimeConfig: true`, `predeploy` `npm run lint`), and `"emulators"` block (`auth: 9099`, `firestore: 8080`, `functions: 5001`, `hosting: 5000`, `ui: 4000`, `singleProjectMode: true`). |
| Firestore Rules | [firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules) | `rules_version = '2'` strict RBAC, ownership isolation, privilege/quota/payment/verification lockouts, suspended-staff immediate denial, and collection-group rules for `payments` and `members`, plus server-only `payment_transactions` & `paymentIdempotency`. |
| Firestore Indexes | [firestore.indexes.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.indexes.json) | `30` composite collection indexes and `1` `COLLECTION_GROUP` field override (`members.uid` `ASCENDING`). |
| Cloud Functions | [index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js) | Node `20`, `firebase-admin ^12.7.0`, `firebase-functions ^6.1.1`; `31` exports (`29` `onCall` + `2` `onRequest` SSLCommerz endpoints) using `defineSecret(...)`. **Requires Firebase Blaze plan**, GCP APIs (`cloudfunctions`, `run`, `cloudbuild`, `artifactregistry`, `secretmanager`, `eventarc`), and `roles/secretmanager.secretAccessor`. |
| Firebase Storage | [storage.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/storage.rules) | Intentional deny-all baseline (`allow read, write: if false;`), omitted from `firebase.json` until Firebase Storage bucket is enabled in Console. Private student files use Supabase private bucket `documents` (`ISSUE-002`). |

---

## 3. Hardening & Schema Gaps Resolved in This Pass

1. **Suspended/Banned Enforcement on Application Tracking Callables (`backend/firebase/functions/index.js`):**
   - `startScholarshipTracking` and `updateScholarshipTracking` previously checked authentication (and Pro status on start) without rejecting suspended or banned accounts.
   - Both callables now reject callers when `suspended === true`, `isBanned === true`, or `request.auth.token?.suspended === true` with `permission-denied`, bringing all user callables to consistent active-account enforcement.
2. **Collection-Group Security Rule for Channel Memberships (`backend/firebase/firestore.rules`):**
   - `CommunityService.watchMembershipChannelIds(uid)` executes `collectionGroup('members').where('uid', isEqualTo: uid)`.
   - Added recursive wildcard rule `match /{path=**}/members/{memberId}` restricting collection-group reads to `resource.data.uid == request.auth.uid || isAdmin() || isModerator()`.
3. **Missing Composite Indexes & Collection-Group Override (`backend/firebase/firestore.indexes.json`):**
   - Audited `.where()`, `.orderBy()`, and `collectionGroup()` queries across `lib/` and `packages/data/lib/` and added 6 missing composite indexes plus 1 `fieldOverrides` entry:
     - `mentor_bookings`: `(mentorId ASC, createdAt DESC)`
     - `mentor_reviews`: `(mentorId ASC, createdAt DESC)`
     - `applications`: `(status ASC, lastUpdated DESC)`
     - `activity_logs`: `(targetCollection ASC, targetId ASC, createdAt DESC)`
     - `support_tickets`: `(status ASC, updatedAt DESC)`
     - `content_reports`: `(priority ASC, createdAt DESC)`
     - `fieldOverrides`: `members.uid` with `queryScope: "COLLECTION_GROUP"`, `order: "ASCENDING"`
4. **Firebase Emulator Configuration & Rules Test Suite:**
   - Added `"emulators"` block to [firebase.json](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/firebase.json).
   - Created [@firebase/rules-unit-testing](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules.test.js) integration suite covering core allow/deny security paths.
   - Expanded [security.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/security.test.js) from 12 to 14 passing suites (added tests for `startScholarshipTracking`, `updateScholarshipTracking`, `verifyApplication`, and `reinstateUser`).
   - Expanded [backend_security_audit_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/security/backend_security_audit_test.dart) to enforce presence of emulator config, all 6 new composite index collections, `COLLECTION_GROUP` override, collection-group rules, and the rules test suite file.

---

## 4. Required Production Secrets & Runtime Parameters (Names Only)

Never commit or print secret values in source code, `config/env/*.json`, logs, or documentation.

| Name | Mechanism | Required Production Setting | Consuming Component |
| --- | --- | --- | --- |
| `GEMINI_API_KEY` | Cloud Functions Secret (`defineSecret`) | Dedicated production Google AI Studio / Gemini key | `aiGenerate` (`aiGenerateHandler`) |
| `SSLCOMMERZ_STORE_ID` | Cloud Functions Secret (`defineSecret`) | Live SSLCommerz Merchant Store ID | `verifySslCommerzPayment`, `confirmAssistancePayment`, `confirmMentorBookingPayment` |
| `SSLCOMMERZ_STORE_PASSWORD` | Cloud Functions Secret (`defineSecret`) | Live SSLCommerz Store Password | `verifySslCommerzPayment`, `confirmAssistancePayment`, `confirmMentorBookingPayment` |
| `SUPABASE_URL` | Cloud Functions Secret (`defineSecret`) | Production Supabase Project URL (`https://<ref>.supabase.co`) | `createDocumentUploadUrl`, `finalizeDocumentUpload`, `getDocumentSignedDownloadUrl`, `deleteUserDocument` |
| `SUPABASE_SERVICE_ROLE_KEY` | Cloud Functions Secret (`defineSecret`) | Production Supabase `service_role` JWT (backend only; never in Flutter clients) | `createDocumentUploadUrl`, `finalizeDocumentUpload`, `getDocumentSignedDownloadUrl`, `deleteUserDocument` |
| `ALLOW_DEMO_UPGRADES` | Functions Runtime Env Param | **`false`** (hard disabled in production) | `grantPremiumDemo` |
| `SSLCOMMERZ_IS_SANDBOX` | Functions Runtime Env Param | **`false`** (use `securepay.sslcommerz.com`) | SSLCommerz validation URL selector |
| `ADMIN_EMAILS` | Functions Runtime Env Param | Comma-separated allowlisted initial admin emails | `bootstrapAdminRole` |

Client-safe build configuration continues to use `--dart-define-from-file=config/env/production.json` (`ENABLE_DEMO_FEATURES=false`, public `SUPABASE_URL`, public `SUPABASE_ANON_KEY`, public Firebase Web/Mobile app options).

---

## 5. Verification Summary & Dependencies on `ISSUE-001` / `ISSUE-002`

- **Emulator & Automated Test Suites Verified Locally:**
  - **Live Firestore Rules Emulator Tests (`firebase emulators:exec --project scholarbird-6b7f3 --only firestore "node --test backend/firebase/firestore.rules.test.js"` with Java `21.0.10`):** **8 / 8 PASS** (live rules engine evaluation against `backend/firebase/firestore.rules`; see [FIREBASE_RULES_TEST_REPORT.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/FIREBASE_RULES_TEST_REPORT.md)).
  - **Mocked Cloud Functions Security Tests (`node --test backend/firebase/functions/security.test.js`):** **14 / 14 PASS** (in-memory Firestore & Auth mocks).
  - JSON validation (`firebase.json`, `backend/firebase/firestore.indexes.json`): **PASS** (`30` composite indexes, `1` collection-group override).
  - JavaScript syntax check (`node --check`): **PASS** (`index.js`, `security.test.js`, `firestore.rules.test.js`).
  - Python scraper & config tests (`python -m pytest backend/tests -q`): **115 PASS** (84 pre-existing `datetime.utcnow()` deprecation warnings).
  - Dart formatting (`dart format --output=none --set-exit-if-changed ...`): **PASS** (`96` files).
  - Flutter static analyzer (`flutter analyze --no-fatal-infos --no-pub packages apps test`): **PASS** (`0` errors, `0` warnings, `393` non-fatal info lints).
  - Flutter test suite (`flutter test --no-pub`): **166 / 166 PASS**.
  - Flutter production Web release build (`flutter build web --release --dart-define-from-file=../../config/env/production.json --no-pub`): **PASS** (`Built build\web`, exit `0`).
  - Secret scanner (`python scripts/secret_scan.py --include-history --fail-on-worktree`): **WORKTREE PASS** (exit `0`; history flags pre-existing `ISSUE-001` commit `69831a3b85e3`).
- **Remaining Production Actions (Not Executed Automatically):**
  - Live GCP IAM rotation & Git branch history cleanup (`ISSUE-001`).
  - Live Supabase `storage_policies.sql` execution (`ISSUE-002`).
  - Provision secrets (`firebase functions:secrets:set`) and run guarded deploy via [scripts/firebase_preflight.py](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/scripts/firebase_preflight.py) (staging first per [MASTER_PROMPT_13_EXTERNAL_SERVICES_READINESS.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/MASTER_PROMPT_13_EXTERNAL_SERVICES_READINESS.md), then `scholarbird-6b7f3` per [FIREBASE_STAGING_DEPLOYMENT_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/FIREBASE_STAGING_DEPLOYMENT_GUIDE.md)) (`ISSUE-003`).
