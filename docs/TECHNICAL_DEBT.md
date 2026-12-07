# ScholarBird — Post-Migration Technical Debt Register

**Audit Date:** 2026-12-02  
**Classification:** Ordered by Severity (`Critical` -> `High` -> `Medium` -> `Low`).

---

## Critical Technical Debt

### TD-01 — Community & Knowledge Firestore Schema vs Security Rules Mismatch
- **Severity:** Critical
- **Affected Files:**
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart`
  - `backend/firebase/firestore.rules` (lines 330–359, 439–475)
- **Detail:** `FirebaseCommunityRepository` uses keys `authorId`, `body`, `likesCount`, `commentsCount`, `likedBy` and allows student `createPost`, whereas `firestore.rules` mandates `createdBy`, `content`, `authorRole`, `likes: 0`, `comments: 0`, blocks student creation (`isAdmin() || isModerator()`), and blocks like/comment updates. `FirebaseKnowledgeRepository` streams whole `journey_posts` / `reference_resources` collections and filters `published` in Dart, whereas `firestore.rules` validates `is_published == true` (`journey_posts`) and `isPublished == true` (`reference_resources`) per query.
- **Recommended Fix:** Standardize schema keys across `firestore.rules`, `packages/data`, and legacy `lib/moderator/services/community_service.dart`, add query `.where(...)` clauses matching rule conditions, and cover with emulator tests.
- **Verification:** Firestore Emulator test suite validating student read/like/comment and moderator approval workflows.

### TD-02 — `submitContentReport` Cloud Function Missing From Backend
- **Severity:** Critical
- **Affected Files:**
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart` (`FirebaseModerationRepository.submitReport`)
  - `backend/firebase/functions/index.js`
- **Detail:** `submitReport` invokes `submitContentReport` via `FunctionsGateway`, which is absent from `backend/firebase/functions/index.js`.
- **Recommended Fix:** Add `exports.submitContentReport = onCall(...)` (mirroring `moderationApplyAction` audit logging) OR write `content_reports` directly matching lines 381–389 of `firestore.rules`.
- **Verification:** Call `submitReport` against Functions emulator or write matching unit/emulator test.

### TD-03 — Incomplete Linux REST Adapter in `packages/data`
- **Severity:** Critical (Linux desktop)
- **Affected Files:**
  - `packages/data/lib/datasources/linux_rest_backend.dart`
  - `packages/data/lib/repositories/firebase_*.dart`
- **Detail:** `DesktopBootstrap` skips `Firebase.initializeApp` on Linux, yet 8+ repository classes/methods call `FirebaseFirestore.instance` without `_isLinux` handling.
- **Recommended Fix:** Implement REST CRUD + query/collectionGroup operations in `LinuxFirebaseRestAdapter` behind a shared `FirestoreDatasource` abstraction.
- **Verification:** Unit tests mocking `http.Client` for every repository method under `TargetPlatform.linux`.

---

## High Technical Debt

### TD-04 — Unmigrated Legacy UI Features (`lib/` 182 files vs `packages/presentation` 11 files)
- **Severity:** High
- **Affected Files:** Root `lib/`, `packages/presentation/lib/`, `packages/data/lib/`
- **Detail:** ~65% of user/admin/moderator features remain in root `lib/` only (Profile editing, Academic Profile, Preferences, Document Vault Supabase uploads, SOP structured form & PDF export, Profile Analysis report cards, Chat local persistence, Onboarding, Email Verification gate, Notifications inbox/broadcasts, full 18-page Admin & 10-page Moderator workspaces).
- **Recommended Fix:** Migrate legacy features cleanly into `packages/presentation` and `packages/data`, then retire root `lib/` once `test/` imports are migrated.
- **Verification:** Parity checklist completion & zero references to `package:ScholarBird/`.

### TD-05 — Analyzer Exit Code `1` (`230` Workspace Lints, `1` Warning in `lib/`)
- **Severity:** High
- **Affected Files:**
  - `analysis_options.yaml`, `.github/workflows/ci.yml`, `scripts/verify_workspace.ps1`
  - `lib/ai_hub/services/gemini_service.dart:111:56` (`unnecessary_non_null_assertion`)
  - `packages/` & `apps/` (230 `info` lints)
- **Detail:** `flutter analyze packages apps` exits `1` due to `info` lints triggered by strict `analysis_options.yaml` (`always_put_control_body_on_new_line`, `always_put_required_named_parameters_first`, `prefer_expression_function_bodies`, `avoid_catches_without_on_clauses`, `sort_pub_dependencies`, `unawaited_futures`), failing CI immediately.
- **Recommended Fix:** Fix the warning in `gemini_service.dart` and clean the 230 lints in `packages/` + `apps/` (or explicitly tune `analysis_options.yaml` rules).
- **Verification:** `flutter analyze packages apps` exits `0`.

### TD-06 — Scraper-to-Domain Field Drift in `Scholarship` Entity & Mapper
- **Severity:** High
- **Affected Files:**
  - `packages/domain/lib/entities/scholarship.dart`
  - `packages/data/lib/mappers/firestore_mappers.dart`
  - `backend/config/constants.py`
- **Detail:** Python scrapers upload `isFeatured`, `link`, `amount`, `field`, `minCgpa`, `ieltsRequired`, `researchRequired`; `FirestoreMappers.scholarshipFromMap` reads `featured`, `officialUrl`/`url`, `funding`/`fundingType`, silently dropping scraped fields.
- **Recommended Fix:** Expand `domain/entities/scholarship.dart` and fallback mapping in `FirestoreMappers.scholarshipFromMap`.
- **Verification:** Mapper round-trip test against fixture from `assets/scholarbird_scholarships_batch1.json`.

### TD-07 — Missing Firestore Query Filters on `isHidden` Collections & `users/{uid}` Field Guards
- **Severity:** High
- **Affected Files:**
  - `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart`
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart`
  - `backend/firebase/firestore.rules` (lines 178–197, 228–232)
- **Detail:**
  1. `watchScholarships(includeHidden: false)` & `watchMentors(includeDisabled: false)` read the entire collection before filtering, causing `permission-denied` when any hidden document exists for non-admin/non-moderator users.
  2. `users/{uid}` `allow update` omits `freeApplicationsLeft` from the protected keys array.
  3. Generic `match /{subcollection}/{documentId}` allows owners to create/overwrite `users/{uid}/payments/{txId}`.
- **Recommended Fix:** Move `isHidden != true` / `disabled != true` into Firestore queries (aligning indexes), add `freeApplicationsLeft` to blocked update keys, and explicitly set `match /payments/{paymentId} { allow read: if ownsUser(userId) || isAdmin(); allow write: if false; }`.
- **Verification:** Rules tests in `test/admin/admin_applications_rules_test.dart` + Firestore emulator.

### TD-08 — Legacy `lib/` Still Uses Direct `FirebaseFunctions` & Deprecated `dart:html`
- **Severity:** High
- **Affected Files:**
  - `lib/services/admin_cloud_functions.dart`
  - `lib/services/pdf_download_web.dart`
- **Detail:** `AdminCloudFunctions` fails on Windows/Linux (`cloud_functions` has no native plugin), and `pdf_download_web.dart` still imports `dart:html` (deprecated in Flutter 3.44 / Wasm builds).
- **Recommended Fix:** Point legacy facades to `CrossPlatformFunctionsGateway` and `PdfExportService` (from `packages/data`) or retire `lib/` after migration.
- **Verification:** Wasm dry run (`flutter build web --wasm`) passes across all entry points.

---

## Medium Technical Debt

### TD-09 — Unused Package Declarations & Duplicate Platform/Asset Definitions
- **Severity:** Medium
- **Affected Files:**
  - `packages/core/pubspec.yaml` (`http`, `intl`)
  - `packages/data/pubspec.yaml` (`supabase_flutter`, `pdf`, `image_picker`, `file_picker`)
  - `packages/presentation/pubspec.yaml` (`cached_network_image`, `file_picker`, `intl`, `printing`)
  - `apps/desktop/pubspec.yaml` (`file_picker`)
  - Root `android/`, `ios/`, `web/`, `windows/`, `linux/`, `macos/` still duplicated alongside `apps/*/`
- **Recommended Fix:** Trim unused deps or wire pending migrations, and remove root platform folders once root `lib/` is retired and `.env` `FIREBASE_CREDENTIALS_PATH` is relocated cleanly.

### TD-10 — Android Manifest & Gradle Hardening (`com.example.scholarbird`, `usesCleartextTraffic`, KGP Warning)
- **Severity:** Medium
- **Affected Files:**
  - `apps/mobile/android/app/build.gradle.kts`
  - `apps/mobile/android/app/src/main/AndroidManifest.xml`
- **Detail:** Uses placeholder `com.example.scholarbird`, debug signing on release, `usesCleartextTraffic="true"`, and triggers Flutter's Kotlin Gradle Plugin deprecation warning (`cloud_functions` + app `build.gradle.kts`).
- **Recommended Fix:** Configure production `applicationId` (synced with Firebase Android app), release `signingConfig`, remove `usesCleartextTraffic="true"`, and migrate Gradle setup when updating FlutterFire plugins.

### TD-11 — Web Browser URL Sync & Desktop Windows Toolchain Availability
- **Severity:** Medium
- **Affected Files:**
  - `apps/web/lib/presentation/screens/web_shell_screen.dart`
  - `apps/web/lib/app/router/web_router.dart`
- **Detail:** Switching tabs in `WebShellScreen` mutates `_index` locally without updating the browser URL bar; `flutter build windows` could not complete locally because Visual Studio C++ Desktop workload is absent.

### TD-12 — Demo Payment Endpoint (`grantPremiumDemo`) Without Billing Verification
- **Severity:** Medium
- **Affected Files:** `backend/firebase/functions/index.js` (`grantPremiumDemo`), `packages/presentation/lib/subscription/subscription_views.dart`
- **Detail:** Clicking "Activate" grants server-side Pro subscription with zero financial transaction verification. Also `contact_messages` rule (`allow create: if true;`) allows unauthenticated writes without CAPTCHA/App Check.

---

## Low Technical Debt

### TD-13 — Missing `integration_test/` Directory & Uninstalled `melos` Binary
- **Severity:** Low
- **Affected Files:** `melos.yaml`, `docs/project-knowledge/` (references `integration_test/` target), `backend/models/scholarship.py` (`datetime.utcnow()` Python deprecation warnings: 84 warnings during `pytest`).
- **Recommended Fix:** Add `integration_test/` smoke flows, document native Dart `flutter pub get` workspace vs `melos` CLI optionality, and modernize `datetime.now(timezone.utc)` in `backend/`.

### TD-14 — Local Service-Account JSON Location & Supabase RLS Verification Outside Repo
- **Severity:** Low
- **Affected Files:** `android/app/scholarbird-6b7f3-firebase-adminsdk-*.json` (gitignored), Supabase RLS policies
- **Recommended Fix:** Move local admin credentials into a dedicated gitignored `backend/credentials/` directory, update `.env`, and version-control Supabase SQL storage bucket RLS policies under `backend/supabase/`.
