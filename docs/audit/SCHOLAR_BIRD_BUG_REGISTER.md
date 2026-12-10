# ScholarBird Prioritized Bug Register

> Audit Date: 2026-12-10  
> Priorities: `P0` (Security/data loss/payment integrity/crash), `P1` (Core workflow broken/major cross-platform failure), `P2` (Partial brokenness/validation/reliability gap), `P3` (Minor UI/maintainability/test hygiene).

---

## Summary Counts by Priority

- **P0**: 3 bugs (`BUG-001`, `BUG-002`, `BUG-003`)
- **P1**: 8 bugs (`BUG-004` through `BUG-011`)
- **P2**: 6 bugs (`BUG-012` through `BUG-017`)
- **P3**: 3 bugs (`BUG-018` through `BUG-020`)
- **Total Open Bugs Identified**: **20**

---

## Detailed Bug Register

### BUG-001 [P0] — 16 Core Flows Depend on Blaze-Only Firebase Cloud Functions (Violates Spark Plan)
- **Affected Modules**:
  - `packages/data/lib/services/private_document_storage_service.dart` (`createDocumentUploadUrl`, `finalizeDocumentUpload`, `getDocumentSignedDownloadUrl`, `deleteUserDocument`)
  - `packages/data/lib/repositories/firebase_monetization_repository.dart` (`createPaymentSession`, `verifySslCommerzPayment`, `getPaymentTransactionStatus`, `createAssistanceRequest`, `confirmAssistancePayment`, `updateAssistanceRequestStatus`, `confirmMentorBookingPayment`)
  - `packages/data/lib/repositories/firebase_subscription_repository.dart` (`grantPremiumDemo`, `cancelSubscription`)
  - `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart` (`startScholarshipTracking`, `verifyApplication`)
  - `packages/data/lib/repositories/firebase_auth_and_user_repository.dart` (`setUserRole`, `suspendUser`, `reinstateUser`)
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart` (`moderationApplyAction`, `moderationReferToAdmin`)
- **Reproduction Steps**: Run app against Firebase project `scholarbird-6b7f3` on Spark plan and attempt Document upload, Pro checkout/demo activation, Assistance request, Mentor booking checkout, Track Application, Admin Role/Suspend mutation, or Moderator report/application review.
- **Root Cause & Evidence**: `ScholarBirdDependenciesFactory` routes all 18 write/privileged call sites through `CrossPlatformFunctionsGateway` targeting `backend/firebase/functions/index.js` (24 Cloud Functions v2), which cannot be deployed on Firebase Spark.
- **Dependencies**: Cloudflare Workers + Supabase / Firestore Security Rules architecture alignment.
- **Proposed Fix**: Move server-secret operations (SSLCommerz checkout/IPN, Supabase `documents` signed URL minting, RBAC/moderation verification endpoints using Firebase REST + verified JWT/Admin/Service-account logic or Worker) to Cloudflare Workers / external Spark-compatible backend; enable safe direct Firestore rules where server secrets aren't needed.
- **Verification Test**: Integration contract tests against Cloudflare Worker endpoints verifying auth, RBAC, and fail-closed persistence without Firebase Cloud Functions.
- **Status**: **Open**

---

### BUG-002 [P0] — Client-Tamperable Pricing & Commission on `mentor_bookings` (Payment Integrity Bypass)
- **Affected Modules**: `backend/firebase/firestore.rules:394-410`, `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart:276-299`, `backend/firebase/functions/index.js:1530-1572`
- **Reproduction Steps**: Authenticated student calls Firestore directly to create a `mentor_bookings` doc with `packageId: "fake_id"`, `price: 0.01`, `commissionRate: 0`, `platformFee: 0`, `mentorPayout: 0.01`, then initiates payment session.
- **Root Cause & Evidence**: `firestore.rules:394-410` validates only that `price >= 0` and `0 <= commissionRate <= 1` on client create, without reading `/mentor_packages/{packageId}`; `resolvePurchaseOrderTx` (`functions/index.js:1541-1558`) falls back to `booking.price` when `pkgSnap` doesn't exist.
- **Dependencies**: BUG-001 (Booking/payment orchestration).
- **Proposed Fix**: Require server/Worker creation of `mentor_bookings` from authoritative `mentor_packages/{packageId}` pricing + locked `commissionRate: 0.15`, OR enforce package existence + price match + exact 0.15 fee in `firestore.rules` and fail if `pkgId` doesn't resolve in payment session creation.
- **Verification Test**: Firestore Rules test (`firestore.rules.test.js`) + Worker/CF test asserting tampered price/commissionRate creates fail with `PERMISSION_DENIED` / `invalid-argument`.
- **Status**: **Open**

---

### BUG-003 [P0] — Git History Retains Deleted Firebase Admin SDK Service Account Path
- **Affected Modules**: Git history (`69831a3b85e3967d627d06ac6adfa345b36c2481:scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json`), `scripts/secret_scan.py:349`, `.github/workflows/ci.yml:23`
- **Reproduction Steps**: Run `python3 scripts/secret_scan.py --include-history --fail-on-worktree`.
- **Root Cause & Evidence**: File was removed in a later commit, but commit `69831a3b85e3` still carries its blob in `.git` history; CI runs `--fail-on-worktree` without `--fail-on-history`, allowing `[CRITICAL][git_history]` to exit `0`.
- **Dependencies**: None.
- **Proposed Fix**: Confirm key revocation in GCP Console (`scholarbird-6b7f3`), purge from git history (`git filter-repo`), then enable `--fail-on-history` in `.github/workflows/ci.yml:23`.
- **Verification Test**: `python scripts/secret_scan.py --include-history --fail-on-history` exits `0`.
- **Status**: **Open**

---

### BUG-004 [P1] — Linux Desktop Broken on 7 of 9 Data Repositories (`MissingPluginException`)
- **Affected Modules**: `packages/data/lib/datasources/linux_rest_backend.dart`, `packages/data/lib/scholarbird_dependencies_factory.dart`, `packages/data/lib/repositories/firebase_auth_and_user_repository.dart:210-216`, `firebase_scholarship_and_application_repository.dart:335-530`, `firebase_community_mentor_knowledge_repository.dart`, `firebase_monetization_repository.dart`, `firebase_notification_and_document_repository.dart`, `firebase_subscription_repository.dart`
- **Reproduction Steps**: Build/run `apps/desktop` on Linux. Navigate to Applications, Community, Mentors, Notifications, Documents, Subscription, or Admin/Moderator queues.
- **Root Cause & Evidence**: `DesktopBootstrap.initialize()` intentionally skips `Firebase.initializeApp()` on Linux (`isLinux`), creating `LinuxFirebaseRestAdapter`. However, `ScholarBirdDependenciesFactory` only passes `linuxAdapter` to `FirebaseAuthRepository`, `FirebaseUserRepository`, and `FirebaseScholarshipRepository`. Even `FirebaseUserRepository.updateProfile()` (`line 211`) lacks a Linux REST path, and `LinuxFirebaseRestAdapter` has no `setDocument`/`patchDocument`/`addDocument`/`deleteDocument` write methods! All other repositories invoke `FirebaseFirestore.instance` directly, throwing `MissingPluginException` / uninitialized `[core/no-app]` on Linux.
- **Dependencies**: `LinuxFirebaseRestAdapter` write + query expansion.
- **Proposed Fix**: Add Firestore REST write (`createDocument`, `patchDocument`, `deleteDocument`, structured queries) methods to `LinuxFirebaseRestAdapter` and wire REST fallbacks into all repositories when `_isLinux`.
- **Verification Test**: Desktop Linux unit tests with mocked `http.Client` for every repository's read/write operations on Linux target platform.
- **Status**: **Open**

---

### BUG-005 [P1] — Production Release Config Ships Empty `GEMINI_PROXY_URL` Breaking All Release AI Features
- **Affected Modules**: `config/env/production.json:6`, `.github/workflows/release.yml:72-76, 120-125, 153-155`, `packages/data/lib/repositories/cloud_ai_repository.dart:184-188, 304-308, 374-378`
- **Reproduction Steps**: Build Web, Android, or Windows via `release.yml` (uses `--dart-define-from-file=config/env/production.json`). Attempt to open AI Advisor, Chat, SOP Generator, or Flyer Scan.
- **Root Cause & Evidence**: `production.json` sets `"GEMINI_PROXY_URL": ""` and `release.yml` never injects `--dart-define=GEMINI_PROXY_URL=${{ secrets.GEMINI_PROXY_URL }}`. `CloudAiRepository` intentionally fails closed when `_isReleaseMode` is true and proxy URL is empty, making all AI features non-functional in production builds.
- **Dependencies**: Cloudflare Worker (`backend/cloudflare/gemini-proxy-worker/`) URL deployment.
- **Proposed Fix**: Populate/pass `GEMINI_PROXY_URL` (HTTPS Worker URL) in `release.yml` / environment config and verify non-empty in release config tests.
- **Verification Test**: Extend `test/release/release_configuration_test.dart` and `test/ai/gemini_proxy_and_chat_restoration_test.dart`.
- **Status**: **Open**

---

### BUG-006 [P1] — Mobile & Desktop Missing Edit Profile, Documents Vault, and Notifications UI (AI Blocker!)
- **Affected Modules**: `apps/mobile/lib/presentation/screens/mobile_shell_screen.dart:49-54`, `apps/desktop/lib/presentation/screens/desktop_shell_screen.dart:94-99`, `apps/web/lib/presentation/screens/web_edit_profile_view.dart`, `web_documents_view.dart`, `web_notifications_view.dart`, `packages/presentation/lib/ai_hub/ai_hub_views.dart:94-105`
- **Reproduction Steps**: Run `apps/mobile` or `apps/desktop` as a new student without `degree`/`preferredStudyCountries` set, open `Profile & Resources` (no Edit Profile, no Documents, no Notifications), then open `AI Advisor`: `"Find My Top Matches"` is permanently disabled!
- **Root Cause & Evidence**: `WebEditProfileView`, `WebDocumentsView`, and `WebNotificationsView` live inside `apps/web/lib/presentation/screens/` and are wired only via `WebShellScreen` (`extraActions`). Neither `MobileShellScreen` nor `DesktopShellScreen` passes `extraActions` or renders a notification bell.
- **Dependencies**: BUG-001 (Documents Vault Spark backend) & BUG-004 (Linux writes).
- **Proposed Fix**: Promote platform-neutral `EditProfileView`, `DocumentsVaultView`, and `NotificationsView` (+ bell indicator) into `packages/presentation/` using cross-platform `file_picker` / `image_picker` and wire them in `StudentProfileView` / `MobileShellScreen` / `DesktopShellScreen`.
- **Verification Test**: Widget parity tests in `test/architecture/presentation_and_apps_smoke_test.dart` covering Mobile & Desktop shells opening Edit Profile, Documents, and Notifications.
- **Status**: **Open**

---

### BUG-007 [P1] — Linux Desktop `signUpStudent` Omits Firestore User Doc + `reloadCurrentUser` Never Refreshes Verification
- **Affected Modules**: `packages/data/lib/repositories/firebase_auth_and_user_repository.dart:82-84, 138-140`, `packages/data/lib/datasources/linux_rest_backend.dart:87-106`
- **Reproduction Steps**: On Linux Desktop, sign up via `SignUpView`, OR tap "I Verified" on `EmailVerificationBanner` after clicking verification link.
- **Root Cause & Evidence**: `signUpStudent()` returns `_linuxAdapter.signUp(...)` early before writing `users/{uid}`; `reloadCurrentUser()` returns cached `_linuxAdapter?.currentUser` without calling IdentityToolkit `accounts:lookup`.
- **Dependencies**: BUG-004.
- **Proposed Fix**: Write initial `users/{uid}` document over REST in `signUpStudent` on Linux and query `accounts:lookup` in `LinuxFirebaseRestAdapter.reloadCurrentUser()`.
- **Verification Test**: Unit test with mock `http.Client` asserting `users/{uid}` PATCH and `accounts:lookup` calls on Linux.
- **Status**: **Open**

---

### BUG-008 [P1] — Free-User 50-Scholarship Limit & Community Pro-Only Rules Enforced Only in UI
- **Affected Modules**: `backend/firebase/firestore.rules:60-64, 580, 591, 628-640`, `packages/presentation/lib/community/community_views.dart`, `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart:76-87`
- **Reproduction Steps**: Free account queries Firestore `scholarships` (receives up to 200 docs) or `community_posts` (receives pending/hidden/approved posts) or writes comments under `community_posts/{id}/comments`. Expired Pro user (`subscriptionStatus == 'premium'` with past `subscriptionExpiry`) creates a community post.
- **Root Cause & Evidence**: `firestore.rules:60` allows reading all non-hidden scholarships; `line 580` allows reading all community posts (`signedIn()`); `line 591` omits `subscriptionExpiry > request.time` check; `line 629-640` allows any signed-in user to comment; `CommunityFeedView` hides only "New Post" from Free users.
- **Dependencies**: Spark-compatible Pro enforcement in `firestore.rules` (note: expiry enforcement requires `request.time`).
- **Proposed Fix**: Restrict `community_posts` & `comments` reads/writes to active Pro (`subscriptionStatus == 'premium' && (!('subscriptionExpiry' in data) || data.subscriptionExpiry == null || data.subscriptionExpiry > request.time)`) or staff; enforce free-catalogue tier on `scholarships` or Worker endpoint; block direct `comments` count increment by non-staff (`line 604`).
- **Verification Test**: Extend `backend/firebase/firestore.rules.test.js` covering Free user vs active Pro vs expired Pro reads/writes.
- **Status**: **Open**

---

### BUG-009 [P1] — Mentor Payment Currency Mismatch (`USD` vs `BDT`) in Booking Checkout & Revenue Analytics
- **Affected Modules**: `packages/presentation/lib/mentor/mentor_views.dart:1117, 1135`, `packages/domain/lib/entities/mentor.dart:94, 152`, `packages/domain/lib/entities/monetization.dart:300-337`
- **Reproduction Steps**: Book a Mentor package with `currency: 'USD'` (default in `MentorProfile`/`MentorPackage`), OR inspect `_AdminRevenueTab` when database contains both `USD` and `BDT` bookings/payments.
- **Root Cause & Evidence**: `MentorDetailView._bookPackage` (`mentor_views.dart:1135`) passes `p.price` into `expectedAmountBdt`; `RevenueAnalyticsCalculator.compute()` (`monetization.dart:335`) adds `booking.platformFee` and `p.amount` straight into `*Bdt` totals without normalizing currency!
- **Dependencies**: Payment currency specification (BDT-only conversion vs multi-currency tracking).
- **Proposed Fix**: Convert/display explicit currency breakdown (`USD` vs `BDT`) in `AdminRevenueMetrics` & checkout dialog, and reject/convert USD amounts consistently before SSLCommerz initialization.
- **Verification Test**: Unit test in `test/monetization/business_model_and_revenue_test.dart` for mixed-currency bookings/payments.
- **Status**: **Open**

---

### BUG-010 [P1] — CI Failures: 13 Unformatted Dart Files (`flutter-quality`) & Broken Python Test Dependencies (`python-scrapers`)
- **Affected Modules**: `.github/workflows/ci.yml:36, 62-64`, `backend/requirements.txt`, `backend/parser/duplicate.py:43`, 13 Dart files (see `SCHOLAR_BIRD_CI_HEALTH_REPORT.md`)
- **Reproduction Steps**: Run `.github/workflows/ci.yml` commands:
  1) `dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test` → exits `1` (13 files changed).
  2) `pip install -r backend/requirements.txt pytest && python -m pytest backend/tests -v` → fails importing `rapidfuzz`, `bs4`, `httpx`, `dateutil`.
- **Root Cause & Evidence**: 13 recently edited Web/Admin/Moderator Dart files were left unformatted; `backend/requirements.txt` comments out required deps (`beautifulsoup4`, `httpx`, `python-dotenv`, `firebase-admin`) and omits `rapidfuzz` and `python-dateutil`.
- **Dependencies**: None.
- **Proposed Fix**: Run `dart format` across the 13 files; uncomment/pin all runtime & test dependencies (including `rapidfuzz` and `python-dateutil`) in `backend/requirements.txt`.
- **Verification Test**: Both CI commands exit `0`.
- **Status**: **Open**

---

### BUG-011 [P1] — Unauthenticated `contact_messages` Creation & Over-Broad Moderator `/users` PII Read in Firestore Rules
- **Affected Modules**: `backend/firebase/firestore.rules:193, 275, 562-565`
- **Reproduction Steps**: Any unauthenticated client writes docs to `/contact_messages/{id}`. Any moderator reads/lists all `/users/{uid}` docs with full PII (`phone`, `dateOfBirth`, `lastPaymentId`).
- **Root Cause & Evidence**: `contact_messages` `allow create` lacks `signedIn()` (nor rate/field validation); `/users/{userId}` `allow read` grants `isModerator()` unrestricted document reads.
- **Dependencies**: None.
- **Proposed Fix**: Require `signedIn()` (or Worker CAPTCHA/rate-limited endpoint) on `contact_messages`; separate student PII/billing fields into a private subdoc or redact in a public/moderation summary doc.
- **Verification Test**: Emulator rule assertions in `firestore.rules.test.js`.
- **Status**: **Open**

---

### BUG-012 [P2] — Scholarship Live Stream Truncated at `limit(200)` (Catalog Already Has 236+ Items)
- **Affected Modules**: `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart:24, 80`
- **Reproduction Steps**: Open `Scholarships` discovery or Admin Catalogue when Firestore contains > 200 scholarships (screenshots already show `236 Total`).
- **Root Cause & Evidence**: `FirebaseScholarshipRepository._openRawScholarshipStream` defaults to `liveQueryLimit = 200` (`.limit(200)` / `.limit(250)` when `includeHidden`) without `orderBy` or server pagination in `ScholarshipDiscoveryView`.
- **Dependencies**: None.
- **Proposed Fix**: Wire `PaginatedScholarshipRepository.fetchScholarshipsPage` with cursor-based "Load More" pagination or increase/order live catalogue queries safely.
- **Verification Test**: Pagination unit test with > 250 mock scholarship records.
- **Status**: **Open**

---

### BUG-013 [P2] — Legacy `freeApplicationsLeft: 3` Contradicts Pro-Only Tracking & `updateChecklist` Batch Bug
- **Affected Modules**: `packages/data/lib/repositories/firebase_auth_and_user_repository.dart:103`, `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart:424-439`, `backend/firebase/functions/index.js:87-97`
- **Reproduction Steps**: Signup sets `freeApplicationsLeft: 3`, yet `EntitlementPolicy.canStartApplicationTracking` and `startScholarshipTracking` require Pro + 3 documents. Also calling `updateChecklist` writes `/applications/{id}` unconditionally even if the root doc doesn't exist (causing permission-denied on partial `create`-via-`set`).
- **Root Cause & Evidence**: Contradictory product logic between legacy 3-free-apps quota and Pro-only tracking; `updateChecklist` omits `rootSnap.exists` guard that `updateStatus` has (`line 465`).
- **Dependencies**: BUG-001.
- **Proposed Fix**: Align policy (either enforce 3-free quota or remove misleading field) and guard `rootSnap.exists` in `updateChecklist`.
- **Verification Test**: Unit test in `test/architecture/domain_and_data_adapters_test.dart`.
- **Status**: **Open**

---

### BUG-014 [P2] — Feature Regression in Migrated SOP Generator & Profile Analysis (`PdfExportService` & History Unused)
- **Affected Modules**: `packages/presentation/lib/ai_hub/ai_hub_views.dart:700-783`, `packages/data/lib/services/pdf_export_service.dart`
- **Reproduction Steps**: Open `AI Advisor -> SOP Generator` or `Profile Analysis` across Mobile/Web/Desktop. Generate an SOP or analysis.
- **Root Cause & Evidence**: Migrated `AiPromptWorkspaceView` offers only a single text box; unlike legacy `lib/ai_hub/sop/` and `lib/ai_hub/profile_analysis/`, it omits `ScholarshipType` templates, auto-context from user profile/docs, **PDF export** (`PdfExportService` has 0 callers), and Firestore history persistence (`users/{uid}/aiHub/{hubDoc}/items`).
- **Dependencies**: None.
- **Proposed Fix**: Restore structured SOP inputs, PDF export via `PdfExportService`, and Firestore `aiHub` history save/load.
- **Verification Test**: Widget + repository test verifying PDF export invocation and Firestore history save.
- **Status**: **Open**

---

### BUG-015 [P2] — Personal Academic References CRUD & Settings / Password / Account Deletion Missing in Active Apps
- **Affected Modules**: `packages/presentation/lib/profile/profile_views.dart`, `packages/presentation/lib/mentor/mentor_views.dart:2168`, `packages/domain/lib/repositories/repositories.dart`
- **Reproduction Steps**: Inspect `StudentProfileView` and `FacultyReferencePointView` in `packages/presentation`.
- **Root Cause & Evidence**: `KnowledgeRepository.addAcademicReference` / `deleteAcademicReference` have **0 UI callers** (even though `AiAssistantChatView` reads `watchAcademicReferences(uid)`!). No Settings screen, Change Password flow, or Delete Account flow exists in `packages/` or `apps/`.
- **Dependencies**: None.
- **Proposed Fix**: Add Academic References manager + Settings/Account Management view (password change & delete account re-auth) to `packages/presentation` and link from `StudentProfileView`.
- **Verification Test**: Widget tests for reference CRUD and account settings screen.
- **Status**: **Open**

---

### BUG-016 [P2] — Python Tests Silently Pass Without Assertions Under `pytest` + Live Network Test
- **Affected Modules**: `backend/tests/test_duplicate.py`, `test_firestore.py`, `test_normalization.py`, `test_chevening.py`
- **Reproduction Steps**: Run `pytest` on `test_duplicate.py`, `test_firestore.py`, `test_normalization.py`, or `test_chevening.py` (with deps installed) even when `_expect_equal` / `check` / `expect` fails.
- **Root Cause & Evidence**: Custom helper functions (`expect`, `check`, `_expect_equal`) only increment `_FAIL` and return/print without `assert`! `pytest` does not call `main()`, so failures inside those test functions exit `0` unless `assert _FAIL == 0` is enforced. Also `TestCheveningLive.test_two_records_produced_live` hits live `chevening.org` in CI without marking offline/integration.
- **Dependencies**: BUG-010.
- **Proposed Fix**: Replace counter-only checks with real Python `assert` statements and separate live network tests under a `@pytest.mark.live` marker skipped in offline CI.
- **Verification Test**: Intentionally failing check fails `pytest` non-zero.
- **Status**: **Open**

---

### BUG-017 [P2] — `AdminConsoleView` Health Tab Wording References `aiGenerate` Instead of Cloudflare Proxy & Duplicate `test/` Targeting Legacy `lib/`
- **Affected Modules**: `packages/presentation/lib/admin/admin_console_view.dart:919-925`, 12 test files under `test/` importing `package:ScholarBird/...`, `apps/mobile/lib/app/router/mobile_router.dart:11-33`
- **Root Cause & Evidence**: `_AdminHealthTab` hardcodes UI copy `"Gemini AI Server Proxy (aiGenerate)"` / `"Firebase Functions secret"`, while `MobileRouter.buildHomeForRole` is dead code and `ScholarshipApplication` moderator review fails when mirror doc `/users/{uid}/applications/{id}` is absent (`tx.update` in `functions/index.js:538` throws `NOT_FOUND`). Also 12 test files validate legacy `lib/` instead of `packages/presentation`.
- **Dependencies**: None.
- **Proposed Fix**: Update Admin Health copy dynamically from `config.geminiProxyUrl`, migrate legacy tests to `packages/`, remove dead `buildHomeForRole`, and guard `tx.update` with existence check.
- **Verification Test**: Unit & widget tests verifying dynamic proxy label and mirror-safe application updates.
- **Status**: **Open**

---

### BUG-018 [P3] — Mobile & Desktop Routers Drop Named Sub-Routes & Community Composer Leaks/Hardcodes Channel
- **Affected Modules**: `apps/mobile/lib/app/router/mobile_router.dart:48-58`, `apps/desktop/lib/app/router/desktop_router.dart:21-31`, `packages/presentation/lib/community/community_views.dart:43`
- **Root Cause & Evidence**: Named navigation to `/saved`, `/subscription`, `/resources`, `/journey`, `/scholarships`, `/onboarding` on Mobile/Desktop falls through `default:` to `_EntryGate` (Home tab 0). `CommunityFeedView._openComposer` hardcodes `const selectedChannel = 'general'` instead of letting the user choose `'scholarships'`, `'sop'`, `'visas'`, etc., and ignores disposing controllers if dialog throws before `dispose()`.
- **Proposed Fix**: Map canonical `ScholarBirdRoutes` cleanly in `MobileRouter` & `DesktopRouter`; add channel selector dropdown to `_openComposer` with `try/finally` disposal.
- **Verification Test**: Router route-generation unit tests and community composer widget test.
- **Status**: **Open**

---

### BUG-019 [P3] — Flutter Analyzer Reports 570 Info Lint Issues (`packages` + `apps`) / 655 Including `test`
- **Affected Modules**: Across `packages/`, `apps/`, `test/` (plus 1,479 infos in legacy `lib/`)
- **Root Cause & Evidence**: `flutter analyze --no-fatal-infos packages apps` exited `0` (0 errors, 0 warnings), with 570 `info` diagnostics (`always_put_control_body_on_new_line`, `prefer_const_constructors`, `avoid_catches_without_on_clauses`, `sort_pub_dependencies`, etc.).
- **Proposed Fix**: Clean up `info` lints incrementally via `dart fix --apply` and targeted manual fixes.
- **Verification Test**: `flutter analyze packages apps test` reports 0 issues.
- **Status**: **Open**

---

### BUG-020 [P3] — Redundant Legacy Root Tree (`lib/`, 182 Files + Root Platform Folders) Increases Maintenance Drift
- **Affected Modules**: `lib/` (182 `.dart` files), root `android/`, `ios/`, `web/`, `linux/`, `macos/`, `windows/`, `pubspec.yaml`
- **Root Cause & Evidence**: Dual legacy (`lib/`) + modern (`packages/` + `apps/`) trees exist side-by-side; features edited in one (e.g., `lib/moderator/` vs `packages/presentation/lib/moderator/`, or `lib/screens/profile/edit_profile.dart` vs Web-only `WebEditProfileView`) drift apart.
- **Proposed Fix**: Complete feature & test migration out of `lib/` into `packages/*` and `apps/*`, then archive/retire `lib/` once parity is 100%.
- **Verification Test**: All tests pass importing only `package:scholarbird_*` and `apps/*`.
- **Status**: **Open**
