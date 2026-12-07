# ScholarBird — Supabase Private Storage Security Test Report (`ISSUE-002`)

**Test Execution Date:** 2026-12-02  
**Execution Scope Notice:** Automated unit/contract/simulated backend & client tests ran cleanly on the local build host. Live end-to-end execution against the production Supabase project (`unhqqupfesjhjzjioweg.supabase.co`) and Firebase deployment **were NOT executed automatically** (dashboard access & explicit deploy approval required).

---

## 1. Automated Test Coverage Matrix

| Scenario | Test Location | Execution Type | Status |
| --- | --- | --- | --- |
| Unauthenticated / anonymous upload, finalize, download & delete denial | [security.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/security.test.js) | Simulated Cloud Functions (in-memory Firestore + mock `fetch`) | **PASS** (`unauthenticated`) |
| Cross-user download (`getDocumentSignedDownloadUrl`) denial | `security.test.js` | Simulated Cloud Functions | **PASS** (`permission-denied`) |
| Cross-user & Moderator document deletion denial | `security.test.js` | Simulated Cloud Functions | **PASS** (`permission-denied`) |
| Suspended / banned user upload/download denial | `security.test.js` | Simulated Cloud Functions | **PASS** (`permission-denied`) |
| Admin & Moderator authorized applicant download link generation | `security.test.js` | Simulated Cloud Functions | **PASS** (`120s` signed URL) |
| Invalid MIME type (`application/x-msdownload`) & extension mismatch denial | `security.test.js` + [supabase_private_storage_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/security/supabase_private_storage_test.dart) | Simulated Cloud Functions + Flutter Unit Test | **PASS** (`invalid-argument` / `AppException`) |
| Empty (`0 B`) & oversized (`10 MB + 1 B`) upload denial | `security.test.js` + `supabase_private_storage_test.dart` | Simulated Cloud Functions + Flutter Unit Test | **PASS** |
| Path traversal filenames (`../`, `/`, `\`) & cross-UID `storagePath` forgery in `finalizeDocumentUpload` | `security.test.js` + `supabase_private_storage_test.dart` | Simulated Cloud Functions + Flutter Unit Test | **PASS** (`invalid-argument` / `permission-denied`) |
| Signed upload -> HTTP `PUT` retry recovery -> `finalizeDocumentUpload` lifecycle & owner cleanup deletion | `security.test.js` + `supabase_private_storage_test.dart` | Simulated Cloud Functions + `MockClient` Flutter Test | **PASS** |
| Expired signed URL refresh behavior (`getSignedDownloadUrl` mints fresh token per call) | `supabase_private_storage_test.dart` | Mock `FunctionsGateway` Flutter Test | **PASS** (`expiresInSeconds == 120`) |
| SQL policy enforcement (`public = false`, `AS RESTRICTIVE` deny policies, `10 MB` cap) & zero `SUPABASE_SERVICE_ROLE_KEY` / public upload in client code | `supabase_private_storage_test.dart` + [secret_scan.py](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/scripts/secret_scan.py) | Static & Contract Tests | **PASS** |
| Live Supabase PostgreSQL RLS & live storage HTTP checks | — | **Requires Manual Supabase Cutover** | **NOT RUN (Pending Dashboard SQL Apply & Deploy Approval)** |

---

## 2. Final Verification Run Output (`task-1584`)

| Suite | Command | Result |
| --- | --- | --- |
| Dart Formatting | `dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test` | **`FORMAT_CHECK=0`** (`96` files) |
| Flutter Static Analysis | `flutter analyze --no-fatal-infos --no-pub packages apps test/security/supabase_private_storage_test.dart` | **`ANALYZE=0`** (`0` errors, `0` warnings) |
| Flutter Test Suite | `flutter test --no-pub` | **`165 / 165` passed** (`16.30s`) |
| Functions JS Syntax & Suite | `node --check backend/firebase/functions/index.js` & `node --test backend/firebase/functions/security.test.js` | **`FN_CHECK=0`**, **`12 / 12` passed** (`157.15ms`) |
| Python Backend Suite | `python -m pytest backend/tests -q` | **`115 passed, 84 warnings`** (`12.88s`, `PYTEST=0`) |
| Secret Scanner | `python scripts/secret_scan.py --include-history --fail-on-worktree` | **`SECRET_SCAN=0`** (`0` worktree/bundle findings) |
| Web Release Build (`task-1573`, pre-maxBytes tweak) | `cd apps/web && flutter build web --release --dart-define-from-file=../../config/env/production.json --no-pub` | **`WEB_BUILD=0`** (`52.2s`) |
