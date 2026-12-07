# ScholarBird — Master Prompt 12: SSLCommerz Sandbox Readiness & Audit Report

**Firebase Project ID:** `scholarbird-6b7f3`  
**Audit Date:** 2026-12-02  
**ISSUE-004 Status:** **PARTIAL / OPEN — Sandbox Audit, Concurrency & Cross-Platform Fixes Complete; Live Sandbox Transactions BLOCKED Pending Merchant Credentials & Public HTTP Endpoint Deployment**

---

## 1. Files Inspected & Modified

- **Inspected (No Regression Introduced):**
  - `backend/firebase/functions/index.js`, `backend/firebase/firestore.rules`, `backend/firebase/functions/security.test.js`, `backend/firebase/firestore.rules.test.js`
  - `packages/domain/lib/entities/monetization.dart`, `packages/data/lib/repositories/firebase_monetization_repository.dart`, `packages/data/lib/scholarbird_dependencies_factory.dart`
  - `packages/presentation/lib/subscription/payment_checkout_dialog.dart`, `subscription_views.dart`, `assistance_views.dart`, `packages/presentation/lib/mentor/mentor_views.dart`
  - `apps/mobile/android/app/src/main/AndroidManifest.xml`, `apps/web/web/index.html`, `config/env/development.json`, `config/env/testing.json`, `config/env/production.json`
  - `docs/SSLCOMMERZ_PAYMENT_INTEGRATION.md`, `docs/PAYMENT_SECURITY_TEST_REPORT.md`, `docs/PAYMENT_SANDBOX_TEST_GUIDE.md`
- **Modified / Created in Master Prompt 12:**
  - [backend/firebase/functions/index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js)
  - [backend/firebase/functions/.env.example](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/.env.example) *(created — non-secret template)*
  - [backend/firebase/functions/security.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/security.test.js)
  - [apps/mobile/android/app/src/main/AndroidManifest.xml](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/apps/mobile/android/app/src/main/AndroidManifest.xml)
  - [packages/presentation/lib/subscription/payment_checkout_dialog.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/payment_checkout_dialog.dart)
  - [packages/presentation/lib/subscription/assistance_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/assistance_views.dart)
  - [packages/presentation/lib/mentor/mentor_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/mentor/mentor_views.dart)
  - [test/security/backend_security_audit_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/security/backend_security_audit_test.dart)
  - [docs/SSLCOMMERZ_PAYMENT_INTEGRATION.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/SSLCOMMERZ_PAYMENT_INTEGRATION.md), [docs/PAYMENT_SECURITY_TEST_REPORT.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/PAYMENT_SECURITY_TEST_REPORT.md), [docs/PAYMENT_SANDBOX_TEST_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/PAYMENT_SANDBOX_TEST_GUIDE.md), [docs/SCHOLARBIRD_MASTER_ISSUE_TRACKER.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/SCHOLARBIRD_MASTER_ISSUE_TRACKER.md)

---

## 2. Integration Defects & Race Conditions Discovered and Fixed

1. **Fast-IPN Overwrite Race (`createPaymentSession`):** After SSLCommerz `/gwprocess/v4/api.php` returned, `createPaymentSession` unconditionally wrote `status: 'processing'`, creating a race where an early IPN settling `pending -> paid` could be overwritten back to `'processing'`. Fixed by transitioning `pending -> processing` inside `db.runTransaction` only while `cur.status === 'pending'`.
2. **In-Flight Idempotency Conflict (`createPaymentSession`):** Reusing an `idempotencyKey` while the first `gwprocess` HTTP call was still `'pending'` (no `checkoutUrl` yet) previously overwrote the idempotency doc and launched a duplicate session. Fixed to throw `aborted` while `'pending'` and `failed-precondition` once `'paid'`, replaying `'processing'` sessions cleanly.
3. **Validator Missing `tran_id` Bypass (`validateSslCommerzGatewayTransaction`):** Previously used `if (gatewayTranId && gatewayTranId !== tranId)`, which skipped mismatch rejection if `tran_id` was absent from a gateway payload. Fixed to strict `if (!gatewayTranId || gatewayTranId !== tranId)`.
4. **IPN Body Currency Validation (`sslcommerzIpn`):** Added explicit IPN payload `currency` verification against `payment_transactions/{tranId}.currency` before invoking the remote validator.
5. **`mentor_packages` Currency Consistency (`resolvePurchaseOrderTx` & `createPaymentSession`):** Mentor packages may store `'USD'` alongside `'BDT'`. Preserved canonical package/booking currency (`BDT` or `USD`) through order resolution, SSLCommerz init, and validator checks instead of hardcoding `'BDT'`.
6. **Suspended Staff Lockout (`getPaymentTransactionStatus`):** Added `suspended !== true && isBanned !== true` verification before permitting admin/moderator status lookups on other users' transactions.
7. **Firestore Transaction Read Hoisting (`processPaymentRefund`):** Hoisted all `tx.get(...)` calls before `tx.update(...)`/`tx.set(...)` inside the refund transaction.
8. **Android 11+ External HTTPS Launch Intent ([AndroidManifest.xml](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/apps/mobile/android/app/src/main/AndroidManifest.xml)):** Added `<intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>` inside `<queries>` so Android `url_launcher` resolves the browser reliably for SSLCommerz checkout URLs.
9. **Frontend Double-Tap & Safe Launch Guards ([payment_checkout_dialog.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/payment_checkout_dialog.dart), [assistance_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/subscription/assistance_views.dart), [mentor_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/mentor/mentor_views.dart)):** Added default per-order `idempotencyKey`, `https`-only URI validation + `PlatformException` fallback, `_payingRequestId` guard, and `StatefulWidget` `_bookingPackageId` guard (plus cached `_packagesFuture`).

---

## 3. Sandbox Configuration Status

| Check Item | Current Status | Notes |
| --- | --- | --- |
| Sandbox vs Live Host Routing | **READY** | `SSLCOMMERZ_IS_SANDBOX=true` -> `sandbox.sslcommerz.com`; `false` -> `securepay.sslcommerz.com`. |
| Store ID & Password Secrets | **NOT CONFIGURED LOCALLY / BLOCKED** | Defined via `defineSecret('SSLCOMMERZ_STORE_ID')` & `defineSecret('SSLCOMMERZ_STORE_PASSWORD')`; zero `.env` credentials exist locally (non-secret template in `backend/firebase/functions/.env.example`). |
| Firebase Region & Callback Base | **READY (Deploy Needed for Live IPN)** | `us-central1`, project `scholarbird-6b7f3`; overrideable via `SSLCOMMERZ_CALLBACK_BASE_URL` for staged tunnels. |
| Cross-Platform Client Flow | **VERIFIED ON WEB/UNIT TESTS; ANDROID RUNTIME & WINDOWS NATIVE BUILD TOOLCHAIN ABSENT LOCALLY** | Web release build (`--dart-define-from-file=../../config/env/production.json`), Flutter tests & analyzer pass; native Windows C++ / live Android device testing remain gated outside this host (`ISSUE-006`). |

---

## 4. Actual Sandbox Transactions Completed

- **Live SSLCommerz Sandbox Transactions Completed:** **None (0) — BLOCKED**.
  - Merchant Sandbox `Store ID` / `Store Password` are intentionally absent from the repository and have not been provisioned in local `.env` or GCP Secret Manager.
  - Public staging/production Cloud Functions deployment (`firebase deploy`) is prohibited under repository safety rules without explicit authorization.
- All 13 scenarios in [PAYMENT_SANDBOX_TEST_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/PAYMENT_SANDBOX_TEST_GUIDE.md) are prepared for execution and covered by mocked simulation tests in [security.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/security.test.js).

---

## 5. Exact Automated Regression Results (Latest Post-Edit Run)

- `node --check backend/firebase/functions/index.js`: **PASS** (exit `0`).
- `node --test backend/firebase/functions/security.test.js`: **17 / 17 PASSED** (`0` failed, `0` skipped; mocked SSLCommerz HTTP responses & in-memory Firestore/Auth).
- `firebase emulators:exec --project scholarbird-6b7f3 --only firestore "node --test backend/firebase/firestore.rules.test.js"`: **8 / 8 PASSED** (`0` failed, `0` skipped; live local `cloud-firestore-emulator-v1.22.0.jar`).
- `python -m pytest backend/tests -q`: **115 PASSED** (`84` pre-existing `datetime.utcnow()` warnings, exit `0`).
- `dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test`: **PASS** (`97` files, `0` changes, exit `0`).
- `flutter analyze --no-fatal-infos --no-pub packages apps test`: **PASS** (`0` errors, `0` warnings, exit `0`).
- `flutter test --no-pub`: **167 / 167 PASSED** (exit `0`).
- Production Web build (`apps/web`: `flutter build web --release --dart-define-from-file=../../config/env/production.json --no-pub`): **PASS** (`Built build\web` in `54.9s`, exit `0`).
- Secret scanner (`python scripts/secret_scan.py --include-history --fail-on-worktree`): **WORKTREE PASS** (exit `0`; history flags pre-existing `ISSUE-001` commit `69831a3b85e3`).

---

## 6. Blocked Manual Actions & Remaining Production Requirements

1. Provision `SSLCOMMERZ_STORE_ID` and `SSLCOMMERZ_STORE_PASSWORD` (Sandbox first, `SSLCOMMERZ_IS_SANDBOX=true`, `ALLOW_DEMO_UPGRADES=false`) via `firebase functions:secrets:set`.
2. Deploy Functions & Firestore Rules/Indexes on explicit approval (`ISSUE-003`) or expose local emulator via `SSLCOMMERZ_CALLBACK_BASE_URL`.
3. Execute all 13 live Sandbox scenarios in [PAYMENT_SANDBOX_TEST_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/PAYMENT_SANDBOX_TEST_GUIDE.md).
4. Complete `ISSUE-001` (GCP IAM rotation & Git history cleanup) and `ISSUE-002` (Supabase SQL policies) prior to live traffic.
