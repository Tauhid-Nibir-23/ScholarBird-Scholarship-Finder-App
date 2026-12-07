# ScholarBird — Backend Security Audit Report

**Audit Date:** 2026-12-02  
**Firebase Project:** `scholarbird-6b7f3`  
**Branch Audited:** `feat/three-platform-migration`  
**Deployment Status:** Zero production deployments executed; zero production Firebase data modified.

---

## 1. Executive Summary

A full-stack backend security audit was conducted across Cloud Firestore rules ([firestore.rules](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firestore.rules)), Cloud Functions ([index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js)), Gemini API proxy & client configuration ([gemini_service.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/lib/ai_hub/services/gemini_service.dart)), Supabase Storage integration, Python backend credentials ([firebase_config.py](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firebase_config.py)), and git repository secret hygiene.

Code-level and rules-level vulnerabilities (**`SEC-01` through `SEC-14`**) were remediated and verified in unit/contract tests (`node --test` and `flutter test`). Three operational/infrastructure risks that require manual cloud console actions or non-local changes remain **UNRESOLVED** and are highlighted explicitly below so they are not overlooked before production launch.

---

## 2. Verification Summary & Test Limitations

- **`node --check backend/firebase/functions/index.js`:** Syntax verified (`0`).
- **`node --test backend/firebase/functions/security.test.js`:** Real exported Cloud Function handlers executed against an in-memory Firestore/Auth/`onCall` test harness ([security.test.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/security.test.js)).
- **`flutter analyze --no-fatal-infos`:** Verified clean (`0` errors, `0` warnings; `info` lints remain).
- **`flutter test`:** Includes security regression suite ([backend_security_audit_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/security/backend_security_audit_test.dart)), rules/contract assertions ([backend_rules_and_functions_contract_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/qa/backend_rules_and_functions_contract_test.dart)), and admin applications rules checks ([admin_applications_rules_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/admin/admin_applications_rules_test.dart)).
- **`python -m pytest backend/tests -q`:** Verified Python backend suite passes (`111` tests).
- **Important Emulator Limitation:** The Windows build host has Firebase CLI `15.25.0` installed, but no cached Firebase Emulator Suite binaries (`NO_CACHED_EMULATORS`) and no Java emulator download offline. Therefore, `firestore.rules` changes were verified via structural regex/contract assertions rather than live Firebase Rules Simulator execution against the local emulator.

---

## 3. Audit Findings by Domain

### 3.1 Firestore Security (`backend/firebase/firestore.rules`)
- **AI Rate Limit Bypass (`SEC-01` — Fixed):** The `/users/{userId}/{subcollection}/{documentId}` catch-all rule did not exclude `'aiHub'`, permitting authenticated owners to delete or reset `users/{uid}/aiHub/rateLimit` and defeat `aiGenerate` rate limiting. Added an explicit `allow write: if false;` match on `users/{userId}/aiHub/{rateDoc}` and excluded `'aiHub'` from `{subcollection}`.
- **Application Tampering & Mirror Deletion (`SEC-02` — Fixed):** `/users/{userId}/applications/{applicationId}` permitted unrestricted `create`, `update`, and `delete` by the owner, and `/applications/{applicationId}` allowed updates even after admin decision (`accepted`/`rejected`/`awarded`) without protecting review/decision fields (`reviewedBy`, `reviewerNotes`, `adminNotes`, `documentsSnapshot`, `profileSnapshot`). Locked client deletion to admins only, enforced `IN_PROGRESS` on create, restricted student updates to `IN_PROGRESS`/`SUBMITTED`, and locked all review/audit/snapshot keys.
- **Document Self-Verification (`SEC-03` — Fixed):** `/users/{userId}/documents/{documentId}` previously allowed owners to write `verificationStatus`, `verifiedBy`, `verifiedAt`, and `verificationNote`. Blocked clients from writing/modifying verification keys.
- **Signup & Ban Bypass (`SEC-04` — Fixed):** User signup creation did not reject `isBanned`, `subscriptionPlan`, `subscriptionExpiry`, `paymentGateway`, or inflated `freeApplicationsLeft`; updates omitted `isBanned`/`subscriptionCancelledAt` from protected fields and allowed suspended/banned users to mutate profiles; `isAdmin()` and `isModerator()` did not check `isBanned != true`. All locked.
- **Mentor Marketplace, Community & Support Tickets (`SEC-05`–`SEC-07` — Fixed):**
  - Constrained `mentor_bookings` creation (`pending` + non-negative numbers or `freeCallStatus == 'requested'`) and restricted student updates exclusively to `status: 'cancelled'`. Added `1..5` rating bounds on `mentor_reviews`.
  - Split `community_posts` non-staff counters so `comments` can only increment by `+1` and `likes`/`likedBy` allow only single-UID self toggles; enforced `authorRole == 'student'` for non-staff comments.
  - Required parent ticket ownership on `support_tickets/{ticketId}/messages/{messageId}` creation (`get(...).data.userId == request.auth.uid`), bounded `contact_messages` payloads (`<= 15` keys, `status == 'open'`), and enforced field restrictions on moderator `support_tickets` / `contact_messages` updates.

### 3.2 Cloud Functions (`backend/firebase/functions/index.js`)
- **Stale Custom Claims Privilege Window (`SEC-08` — Fixed):** `assertModerator` previously skipped Firestore lookup whenever `request.auth.token.role` existed, leaving demoted or suspended staff with valid access until JWT expiration, and did not check `isBanned`. Updated `assertModerator` to always read live `users/{uid}`, enforced `suspended`/`isBanned` checks, and synced Auth Custom Claims + `revokeRefreshTokens` on role changes and suspensions.
- **Role Management Parameter Bug & Self-Lockout (`SEC-09` — Fixed):** `FirebaseUserRepository.setRole` sent `'role'`, whereas `exports.setUserRole` only read `request.data?.targetRole`. Fixed both sides and prevented admins from demoting or suspending themselves.
- **Unverified Email Admin Bootstrap (`SEC-10` — Fixed):** `bootstrapAdminRole` did not verify `request.auth.token?.email_verified === true` or check `suspended`/`isBanned`. Now strictly enforced.
- **Path Traversal & Report Flooding (`SEC-11` — Fixed):** Added `assertSafeDocId` (`^[A-Za-z0-9._-]{1,128}$`) across all callables accepting IDs, allowlisted `contentType`/`reason` in `submitContentReport`, and added a `15/hour` per-user rate limit.

### 3.3 Gemini API Security
- **API Key Placement & Log Redaction (`SEC-12` — Fixed):** `aiGenerate` previously sent `GEMINI_API_KEY` in the URL query string (`?key=...`). Moved authentication to the `'x-goog-api-key'` HTTP header, restricted `responseMimeType` to `['', 'text/plain', 'application/json']`, added `sanitizeErrorMessage()` to scrub any keys/URLs/bearer tokens from logs and client `HttpsError`s, and enforced suspended/banned check on `action: 'status'`.
- **Client Release Guard (`SEC-13` — Fixed):** Updated [gemini_service.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/lib/ai_hub/services/gemini_service.dart) `_resolveDevApiKey()` to return `null` whenever `kReleaseMode == true`, ensuring release builds on Mobile, Web, and Desktop never bundle or invoke direct `GEMINI_API_KEY` calls. Verified zero `GEMINI_API_KEY` / `GOOGLE_API_KEY` assets exist in any `pubspec.yaml`.

### 3.4 Subscription & Payment Security
- **Atomic Server-Priced Upgrades & SSLCommerz Validation (`SEC-14` — Fixed):**
  - Updated `grantPremiumDemo` to write `users/{uid}` and `users/{uid}/payments/{txId}` **atomically inside a single `db.runTransaction`**, derive `amount` and `currency` (`BDT`) exclusively from server-side `PREMIUM_PLANS.priceBdt` (ignoring tampered client amounts), enforce `suspended`/`isBanned` checks, apply a `10/hour` rate limit, and obey `ALLOW_DEMO_UPGRADES=false`.
  - Implemented `verifySslCommerzPayment` (`SSLCOMMERZ_STORE_ID`, `SSLCOMMERZ_STORE_PASSWORD` secrets) performing server-to-server validation against SSLCommerz's `validationserverAPI.php`, verifying `VALID`/`VALIDATED` status, transaction ID match, `BDT` amount match, and replay prevention.

---

## 4. Unresolved Security Risks (Action Required Before Production)

| Severity | Risk ID | Unresolved Risk & Operational Action Needed |
| --- | --- | --- |
| **CRITICAL** | **RISK-01** | **Exposed Service Account Key in Git History & Workspace Location:** `git log --all` confirms `scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json` was previously committed in git history (though deleted from `HEAD`). Additionally, the active local Admin SDK JSON (`android/app/scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json`, untracked/`.gitignore`d) resides inside `android/app/`. **Action Required:** Immediately **revoke** key `0a5297df90` (and rotate `e920279645`) in Google Cloud IAM, purge the old JSON from git history (`git filter-repo`), move any active backend key outside the Flutter/Android directory, and untrack `android/app/google-services.json` if desired (applying Android package + HTTP referrer restrictions to public Firebase API keys in Google Cloud Console). |
| **CRITICAL** | **RISK-02** | **Supabase Storage Public `documents` Bucket & Unauthenticated `anon` Access:** Because ScholarBird uses Firebase Auth rather than Supabase Auth, Flutter storage uploads (`documents`, `profile-images`, `mentor-images`, `reference-resources`) authenticate to Supabase solely via the client `anon` JWT (`SupabaseConfig`). Current error strings and docs expect `'documents'` (containing Passports, National IDs, and Transcripts) to be **public** with `anon` write policies. **Action Required:** Apply [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql) on the live Supabase database, flip `documents` to private (`public = false`), drop broad `anon` insert/update/delete policies, and route private document uploads/downloads through a Firebase Cloud Function minting short-lived signed URLs using `SUPABASE_SERVICE_ROLE_KEY` (or configure Supabase Third-Party Auth for Firebase). |
| **HIGH** | **RISK-03** | **Demo Payment Endpoint Active by Default (`grantPremiumDemo`):** Both `FirebaseSubscriptionRepository.activatePlan` and legacy `SubscriptionService.activatePremiumDemo` invoke `grantPremiumDemo`, and `ALLOW_DEMO_UPGRADES` defaults to allowed so current QA/demo flows remain intact. **Action Required:** Before accepting real payments, configure `ALLOW_DEMO_UPGRADES=false` in Firebase Functions environment, configure `SSLCOMMERZ_STORE_ID`/`SSLCOMMERZ_STORE_PASSWORD` secrets via Firebase Secrets Manager, and switch client billing flows to invoke `verifySslCommerzPayment`. Also note `backend/firebase/storage.rules` was created as a locked-down baseline but is not wired in `firebase.json` until Firebase Storage is provisioned. |
