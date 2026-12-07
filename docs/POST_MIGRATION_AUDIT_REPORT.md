# ScholarBird — Complete Post-Migration Audit Report

**Audit Date:** 2026-12-02  
**Project:** ScholarBird — Fly Towards Your Future  
**Firebase Project ID:** `scholarbird-6b7f3`  
**Workspace Architecture:** Native Dart Pub Workspace (`Flutter 3.44.2`, `Dart 3.12.2`)

---

## 1. Executive Summary

ScholarBird's three-platform Pub Workspace migration cleanly established the five-package layered core (`domain`, `core`, `design_system`, `data`, `presentation`) and three platform entry apps (`apps/mobile`, `apps/web`, `apps/desktop`), alongside critical Phase-1 security hardening (`firestore.rules` signup lockdown, `aiGenerate` Cloud Function Gemini proxy, `.env` asset removal, `pro_six_months` backend alignment, and mojibake cleanup).

However, inspecting the migrated implementation end-to-end reveals **several Critical and High severity gaps** that must be addressed before declaring full three-platform parity or production readiness:

1. **Critical Schema & Rule Mismatches in `packages/data` vs `firestore.rules`:** `FirebaseCommunityRepository` uses field names (`authorId`, `body`, `likesCount`, `commentsCount`, `likedBy`) and student direct writes rejected by `backend/firebase/firestore.rules`, `FirebaseKnowledgeRepository` filters `published` whereas rules require `is_published` / `isPublished`, and `FirebaseModerationRepository.submitReport` calls a non-existent `submitContentReport` Cloud Function.
2. **Critical Linux Desktop Incomplete Adapter Coverage:** `DesktopBootstrap` skips `Firebase.initializeApp` on Linux because FlutterFire has no native Linux C++ plugin, yet `FirebaseUserRepository.updateProfile`, `FirebaseScholarshipRepository` writes/saved-IDs, `FirebaseApplicationRepository`, `FirebaseSubscriptionRepository`, `FirebaseCommunityRepository`, `FirebaseMentorRepository`, `FirebaseKnowledgeRepository`, and `FirebaseModerationRepository` still call `FirebaseFirestore.instance` directly without routing through `LinuxFirebaseRestAdapter`.
3. **High Feature Regression Between Legacy `lib/` and New `apps/`:** Legacy `lib/` (182 files) implements full academic profiles, document uploads, saved scholarships UI, SOP PDF export, email verification enforcement, analytics, moderator management, notifications broadcast composer, and support tickets/contact messages, whereas `packages/presentation/` (11 files) and `apps/{mobile,web,desktop}/` currently ship a streamlined ~35% subset of those screens.
4. **High CI / Analyzer Gate Failure (`ANALYZE_WORKSPACE_EXIT=1`):** Strict lint rules in `analysis_options.yaml` produce `230` `info` lints in `packages/` + `apps/` and `1` `warning` + `1756` `info` lints in root `lib/`, causing `flutter analyze packages apps` (run without `--no-fatal-infos` in `.github/workflows/ci.yml` and `scripts/verify_workspace.ps1`) to exit with code `1`.

---

## 2. Verification Baseline (Observed Directly in This Session)

| Verification Command | Outcome | Observed Output / Notes |
| --- | --- | --- |
| `node --check backend/firebase/functions/index.js` | **PASSED** (`exit 0`) | `FUNCTIONS_SYNTAX=0` |
| `python -m pytest backend/tests -q` | **PASSED** (`exit 0`) | `111 passed, 84 warnings` |
| `flutter test` | **PASSED** (`exit 0`) | `108 passed` (`0` skipped) |
| `flutter analyze packages apps` | **FAILED EXIT** (`exit 1`) | `230 issues found` (`0` errors, `0` warnings; `info` lints trigger non-zero exit under current CLI invocation) |
| `flutter analyze` (workspace root incl. `lib/`) | **FAILED EXIT** (`exit 1`) | `1757 issues found` (`0` errors, `1` warning in `lib/ai_hub/services/gemini_service.dart:111:56`, `1756` `info`) |
| `cd apps/web && flutter build web --no-pub` | **PASSED** (`exit 0`) | Built `apps/web/build/web` in `49.8s` |
| `cd apps/mobile && flutter build apk --debug --no-pub` | **PASSED** (`exit 0`) | Built `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk` in `36.0s` |
| `cd apps/desktop && flutter build windows --no-pub` | **BLOCKED** (`exit 1`) | `Unable to find suitable Visual Studio toolchain` (Visual Studio C++ Desktop workload not installed on host) |
| Native iOS / macOS / Linux builds | **Not Run** | Windows host cannot compile native iOS/macOS (`Xcode`) or Linux GTK binaries |

---

## 3. Architecture Audit Findings

### 3.1 Dependency Direction & Layer Isolation

Observed workspace import scan (`audit_inspect.py`):

- `packages/domain` (15 files): imports `['meta']` only. **Pass — zero Flutter, Firebase, Supabase, or Gemini dependencies.**
- `packages/core` (7 files): imports `['dart:async', 'flutter', 'scholarbird_domain']`. **Pass — pure config/errors/constants/breakpoints/DI scope.** (`http` and `intl` are declared in `packages/core/pubspec.yaml` but currently unused in `packages/core/lib/`).
- `packages/design_system` (6 files): imports `['flutter', 'scholarbird_core']`. **Pass.**
- `packages/data` (13 files): imports `['cloud_firestore', 'cloud_functions', 'dart:async', 'dart:convert', 'dart:js_interop', 'dart:typed_data', 'firebase_auth', 'flutter', 'google_generative_ai', 'http', 'printing', 'scholarbird_core', 'scholarbird_domain', 'shared_preferences', 'web']`. **Circular dependency check: none.** (`supabase_flutter`, `pdf`, `image_picker`, `file_picker` are declared in `packages/data/pubspec.yaml` but not yet imported in `packages/data/lib/`).
- `packages/presentation` (11 files): imports `['dart:async', 'flutter', 'scholarbird_core', 'scholarbird_design_system', 'scholarbird_domain', 'url_launcher']`. **Pass — zero direct Firebase, Supabase, or Gemini imports.**
- `apps/mobile`, `apps/web`, `apps/desktop` (5 files each): import workspace packages + `firebase_core`, `supabase_flutter`.

### 3.2 Critical & High Architecture Findings

#### [CRITICAL-01] Community & Knowledge Repositories Conflict with `firestore.rules`
- **Severity:** Critical
- **Affected Files:**
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart`
  - `backend/firebase/firestore.rules` (lines 330–359, 439–475)
- **Reproduction Steps:**
  1. Launch `apps/mobile`, `apps/web`, or `apps/desktop` as a Student (`role == 'user'`).
  2. Open **Community** -> tap **New Post** -> submit, OR tap **Like** / post a **Comment**.
  3. Open **Journey Stories** or **Reference Resources** seeded with legacy `is_published` / `isPublished`.
- **Findings:**
  - `firestore.rules` lines 441–448 restrict `community_posts` creation to `(isAdmin() || isModerator())` and require `createdBy`, `content`, `authorRole in ['admin', 'moderator']`, `likes == 0`, `comments == 0`. `FirebaseCommunityRepository.createPost` writes `authorId`, `body`, `status: 'pending'`, `likesCount`, `commentsCount`, `likedBy`, which fails rule validation for students AND moderators.
  - `community_posts` `allow update` (lines 449–453) allows only `isAdmin()` or author edits to `['title', 'content', 'updatedAt']` — `toggleLike` and `addComment` (`commentsCount` increment) fail with `permission-denied` for students.
  - `comments` `allow create` (lines 461–466) requires `createdBy`, `content`, `authorRole`, whereas `FirebaseCommunityRepository.addComment` writes `authorId` and `body`.
  - `journey_posts` rule (line 334) requires `resource.data.is_published == true` and `reference_resources` (line 347) checks `isPublished == true`, whereas `FirebaseKnowledgeRepository` filters `data['published'] != false` without filtering at query level (causing signed-in student collection reads to fail with `permission-denied` whenever a single draft document exists!).
- **Recommended Solution:**
  - Align `FirebaseCommunityRepository` field names and add explicit Firestore query `.where('is_published', isEqualTo: true)` / `.where('isPublished', isEqualTo: true)` matching `firestore.rules`, OR create a Cloud Function (`submitCommunityPost` / `toggleCommunityLike` / `moderateCommunityPost`) alongside updated `firestore.rules` supporting student-authored `'pending'` posts (or keep legacy moderator-channel publishing cleanly documented).
- **Verification Method:** Firestore emulator rule tests (`@firebase/rules-unit-testing`) exercising student post creation, like toggle, comment submission, and student reads on collections containing draft `journey_posts`/`reference_resources`.

#### [CRITICAL-02] Missing Cloud Function `submitContentReport` Referenced by `FirebaseModerationRepository`
- **Severity:** Critical
- **Affected Files:**
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart`
  - `backend/firebase/functions/index.js`
  - `backend/firebase/firestore.rules` (lines 376–391)
- **Reproduction Steps:**
  1. Call `ScholarBirdScope.of(context).moderationRepository.submitReport(...)`.
  2. Request dispatches `httpsCallable('submitContentReport')` / HTTPS POST `/submitContentReport`.
- **Findings:** `submitContentReport` does not exist in `backend/firebase/functions/index.js` (`CALLED_BUT_MISSING_IN_JS: ['submitContentReport']`). Meanwhile, `firestore.rules` explicitly authorizes client-side `create` on `/content_reports/{reportId}` (`status == 'open'`, `reporterId == request.auth.uid`), which legacy `lib/services/moderator/reports_service.dart` uses.
- **Recommended Solution:** Either implement `exports.submitContentReport = onCall(...)` in `backend/firebase/functions/index.js` or align `FirebaseModerationRepository.submitReport` to write validated initial `open` reports directly to `content_reports` (with Linux REST write support).
- **Verification Method:** Unit + Cloud Functions syntax/emulator test submitting a report and verifying document creation in `content_reports`.

#### [CRITICAL-03] Incomplete Linux Desktop Adapter Coverage (`MissingPluginException` / `core/no-app`)
- **Severity:** Critical (Linux desktop only)
- **Affected Files:**
  - `apps/desktop/lib/app/config/desktop_bootstrap.dart`
  - `packages/data/lib/datasources/linux_rest_backend.dart`
  - `packages/data/lib/repositories/firebase_auth_and_user_repository.dart`
  - `packages/data/lib/repositories/firebase_scholarship_and_application_repository.dart`
  - `packages/data/lib/repositories/firebase_subscription_repository.dart`
  - `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart`
- **Reproduction Steps:**
  1. Run `apps/desktop` on Linux (`defaultTargetPlatform == TargetPlatform.linux`).
  2. `DesktopBootstrap.initialize()` skips `Firebase.initializeApp()`.
  3. Navigate to **Applications**, **Community**, **Mentor Hub**, **Manage Subscription**, **Saved Scholarships**, **Profile update**, or **Admin/Moderator tabs**.
- **Findings:** `LinuxFirebaseRestAdapter` only implements read paths for Auth, `UserRepository.watchProfile/fetchProfile/watchAllUsers`, and `ScholarshipRepository.watchScholarships/getById`, and lacks Firestore write (`setDocument`/`updateDocument`/`addDocument`) & `collectionGroup` methods. All remaining repositories call `FirebaseFirestore.instance`, throwing `[core/no-app]` on Linux.
- **Recommended Solution:** Add `setDocument`, `updateDocument`, `addDocument`, `deleteDocument`, and `collectionGroup` REST helpers to `LinuxFirebaseRestAdapter`, create a unified `FirestoreDataSource` interface implemented by `SdkFirestoreDataSource` (Android/iOS/Web/Windows/macOS) and `RestFirestoreDataSource` (Linux), and remove all raw `FirebaseFirestore.instance` references from repository methods.
- **Verification Method:** Unit tests with `MockClient` simulating Linux REST writes/queries (`debugDefaultTargetPlatformOverride = TargetPlatform.linux`).

#### [HIGH-01] Legacy `lib/` vs Migrated `apps/` Dual-Implementation Divergence & Unmigrated Modules
- **Severity:** High
- **Affected Files:**
  - Root `lib/` (`182` `.dart` files) vs `packages/presentation/lib/` (`11` `.dart` files) & `apps/{mobile,web,desktop}/lib/`
  - `lib/services/admin_cloud_functions.dart`, `lib/services/pdf_download_web.dart`
- **Reproduction Steps:** Compare screens available in `lib/main.dart` (`HomeScreen`, `SopGeneratorScreen`, `ProfileAnalysisScreen`, `EditProfileScreen`, `AcademicProfileScreen`, `NotificationsScreen`, `SavedScholarshipsScreen`, `AdminDashboard`, `ModeratorShell`) vs `apps/{mobile,web,desktop}/lib/`.
- **Findings:**
  - New `apps/{mobile,web,desktop}` only execute the `packages/presentation` views (`StudentHomeView`, `ScholarshipDiscoveryView`, `ApplicationsListView`, `CommunityFeedView`, `AiAdvisorView`, `MentorMarketplaceView`, `StudentProfileView`, `AdminConsoleView`, `ModeratorWorkspaceView`). ~65% of legacy features in `lib/` (document upload, SOP PDF export, academic profile editor, saved bookmarks tab, email verification enforcement screen, onboarding screen, admin analytics/activity logs/notifications broadcast/moderator management, moderator support tickets/contact messages) have not yet been migrated into `packages/presentation/`.
  - Conversely, legacy `lib/services/admin_cloud_functions.dart` uses `FirebaseFunctions.instanceFor` directly (failing on Windows/Linux), and `lib/services/pdf_download_web.dart` imports deprecated `dart:html` (whereas `packages/data` uses `package:web`).
- **Recommended Solution:** Migrate remaining legacy features screen-by-screen into `packages/presentation` + `packages/data` contracts (reusing `CrossPlatformFunctionsGateway` and `PdfExportService`), then deprecate and archive `lib/`.
- **Verification Method:** Parity checklist sign-off + migration of root `test/` imports to `packages/*` before retiring `lib/`.

#### [HIGH-02] Strict Analyzer Failure (`flutter analyze` Exits 1) & Legacy Warning
- **Severity:** High
- **Affected Files:**
  - `analysis_options.yaml`, `.github/workflows/ci.yml`, `scripts/verify_workspace.ps1`
  - `lib/ai_hub/services/gemini_service.dart:111:56` (`warning - unnecessary_non_null_assertion`)
  - 230 `info` lints in `packages/` + `apps/` (1,757 total at root)
- **Reproduction Steps:** Run `flutter analyze packages apps` or `flutter analyze` with current `analysis_options.yaml`.
- **Findings:** Flutter CLI exits `1` when lint `info` items are present under strict `analysis_options.yaml` (`always_put_control_body_on_new_line`, `always_put_required_named_parameters_first`, `prefer_expression_function_bodies`, `avoid_catches_without_on_clauses`, `sort_pub_dependencies`, `unawaited_futures`), which will fail `.github/workflows/ci.yml` on push.
- **Recommended Solution:** Fix the `warning` at `lib/ai_hub/services/gemini_service.dart:111:56`, clean the 230 `info` lints inside `packages/` and `apps/`, and decide whether `ci.yml` enforces `--fatal-infos` on `packages/` + `apps/` cleanly.
- **Verification Method:** `flutter analyze packages apps` exits `0` with zero errors, warnings, and infos (or explicitly configured severity).

#### [HIGH-03] `FirestoreMappers.scholarshipFromMap` Misses Python Scraper / Admin Field Names (`isFeatured`, `link`, `sourceUrl`)
- **Severity:** High
- **Affected Files:**
  - `packages/data/lib/mappers/firestore_mappers.dart` (lines 38–54)
  - `backend/config/constants.py` (lines 24–40)
- **Reproduction Steps:** Inspect documents written by `backend/firebase/upload.py` (`isFeatured`, `link`, `amount`, `fundingType`, `field`, `minCgpa`) vs `FirestoreMappers.scholarshipFromMap`.
- **Findings:** `FirestoreMappers.scholarshipFromMap` reads `featured` (not `isFeatured`), `officialUrl ?? url` (not `link` or `sourceUrl`), and `funding ?? fundingType` (missing `amount`, `field`, `minCgpa`, `ieltsRequired`, `researchRequired`).
- **Recommended Solution:** Map `featured: data['isFeatured'] == true || data['featured'] == true`, `officialUrl: (data['officialUrl'] ?? data['link'] ?? data['sourceUrl'] ?? data['url'] ?? '').toString()`, and add `field`, `minCgpa`, `amount` onto `domain/entities/scholarship.dart` and `FirestoreMappers.scholarshipFromMap`.
- **Verification Method:** Mapper unit test verifying a raw Python-scraper Firestore document payload deserializes all fields intact.

---

## 4. Backend & Security Audit Findings

### 4.1 Firestore Collections & Security Rules (`backend/firebase/firestore.rules`)

| Collection / Path | Rules Gate | Status & Audit Notes |
| --- | --- | --- |
| `/scholarships/{id}` | Public-to-signed-in (hides `isHidden == true` unless Admin/Mod); Admin full write; Mod allowlisted edit + create; signed-in `applicationCount + 1` | **Good**, except signed-in client queries without `.where('isHidden', isEqualTo: false)` will fail if any hidden doc exists (`FirebaseScholarshipRepository.watchScholarships` queries entire collection and filters in Dart!). |
| `/applications/{id}` & `/users/{uid}/applications/{id}` | Owner/Admin/Mod read (`collectionGroup` hoisted at line 150); owner `IN_PROGRESS`/`SUBMITTED` updates only; Admin full | **Gap:** Top-level `/applications` requires `status == 'IN_PROGRESS'`, while `FirebaseApplicationRepository.updateStatus` writes `'accepted'`/`'rejected'`/`'under_review'` (OK for Admin; blocked if Moderator updates without Cloud Function). |
| `/users/{uid}` | Owner/Admin/Mod read; `create` restricts `role == 'user'`, `isAdmin == false`, `isModerator == false`, `suspended == false`, `premium == false`, `subscriptionStatus == 'free'`; `update` blocks role/premium/ban keys | **Hardened in Phase 1**, but **`freeApplicationsLeft`** is missing from the forbidden `affectedKeys` list on `users/{uid}` `update` (students could reset their own `freeApplicationsLeft`!). |
| `/users/{uid}/aiHub/{hubDoc}/items/{itemId}` | Owner or Admin read/write | **Fixed in Phase 1** (also covered in `admin_applications_rules_test.dart`). |
| `/users/{uid}/{subcollection}/{documentId}` | Owner or Admin read/write (excludes `applications`, `documents`) | **Gap:** Catch-all currently allows owner **writes** to `users/{uid}/payments/{txId}`! Only Admin / Cloud Function should write `payments`. |
| `/content_reports/{id}` | Reporter/Admin/Mod read; Reporter `create` with `status == 'open'`; `update`/`delete` Cloud Function only | **Clean**, aligns with `moderationApplyAction` & `moderationAssignReport`. |
| `/community_posts/{id}` & `/comments/{id}` | Read all signed-in; Create Admin/Mod only (`createdBy`, `content`, `authorRole`, `likes: 0`, `comments: 0`) | **Broken parity** with `FirebaseCommunityRepository` (see Critical-01). |
| `/journey_posts/{id}` & `/reference_resources/{id}` | Admin write; Student read gated by `is_published == true` (`journey_posts`) and `isPublished == true` (`reference_resources`) | **Broken query filter** in `FirebaseKnowledgeRepository` (queries full collection without `where` filter!). |
| `/notifications/{id}`, `/activity_logs/{id}`, `/support_tickets/{id}`, `/contact_messages/{id}` | Admin/Mod/Owner scoped; `activity_logs` Cloud Function only (`allow write: if false`) | **Observation:** `contact_messages` has `allow create: if true;` (unauthenticated spam vector — consider App Check or rate-limiting Cloud Function). |

### 4.2 Cloud Functions (`backend/firebase/functions/index.js`)

15 exported v2 `onCall` functions checked (`node --check` passed):
- `startScholarshipTracking`, `updateScholarshipTracking`, `moderationApplyAction`, `moderationAssignReport`, `moderationReferToAdmin`, `verifyApplication`, `verifyDocument`, `setUserRole`, `suspendUser`, `reinstateUser`, `adminListApplications`, `moderatorApplyForApplicant`, `bootstrapAdminRole`, `grantPremiumDemo`, `aiGenerate`.
- **Findings:**
  - `aiGenerate` cleanly uses `defineSecret('GEMINI_API_KEY')` and checks `request.auth`, never leaking keys to clients. **Action needed before release:** set the secret in Firebase (`firebase functions:secrets:set GEMINI_API_KEY`) and deploy functions (`backend/firebase/functions` was recently moved and `aiGenerate` + `pro_six_months` must be deployed!).
  - `grantPremiumDemo` activates `'PREMIUM'` directly for demo/testing without payment gateway webhook verification. Acceptable for demo, **must not ship unmodified as a real paid billing path**.
  - Missing `submitContentReport` (referenced by `packages/data`).

### 4.3 Supabase Storage & Permissions

- No `backend/firebase/storage.rules` exists (Firebase Storage is not used; storage uses 8 Supabase buckets defined in `SupabaseConfig`: `documents`, `profile-images`, `mentor-images`, `scholarship-banners`, `notification-images`, `admin-images`, `reference-resources`, `journey-covers`).
- **Audit Risk (`Medium`):** `SupabaseConfig` uses the publishable `anon` JWT fallback with Supabase client calls (`supabase_flutter`), meaning bucket security relies entirely on Supabase Postgres/Storage RLS policies managed outside this repository (cannot be verified offline from repo files). Also `SupabaseStorageService` has **not yet been migrated into `packages/data`**.

### 4.4 Python Scrapers (`backend/`) & Environment Files

- `backend/` scrapers, `orchestrator.py`, `backend/firebase/upload.py`, and `111` `pytest` tests are intact and passing.
- Local `.env` sits in `.gitignore` and points `FIREBASE_CREDENTIALS_PATH` to a local gitignored `firebase-adminsdk-*.json` inside legacy `android/app/` (intentionally ignored during `apps/mobile/android` copy).
- **Medium Finding:** Keeping `firebase-adminsdk-*.json` inside `android/app/` creates operational risk if any developer alters Gradle sourceSets or commits unignored paths; recommend moving local admin credentials to a dedicated gitignored `backend/credentials/` directory and updating `.env` accordingly.

---

## 5. Dependency & Platform Configuration Audit

- **Pub Workspace:** `pubspec.yaml` (`sdk: ^3.6.0`) resolves all 8 member packages (`packages/{core,design_system,domain,data,presentation}`, `apps/{mobile,web,desktop}`) natively without requiring `melos` CLI (note: `melos` binary is not installed on host, though `melos.yaml` exists).
- **Unused Dependencies in Member `pubspec.yaml`s:**
  - `packages/core/pubspec.yaml`: `http`, `intl` are unused in `packages/core/lib/`.
  - `packages/data/pubspec.yaml`: `pdf`, `file_picker`, `image_picker`, `supabase_flutter` are unused inside `packages/data/lib/` until legacy document/image/PDF builders are migrated.
  - `packages/presentation/pubspec.yaml`: `cached_network_image`, `file_picker`, `intl`, `printing` are unused inside `packages/presentation/lib/` until detail images, document pickers, date formatting, and SOP PDF preview/export are wired.
  - `apps/mobile/pubspec.yaml`, `apps/web/pubspec.yaml`, `apps/desktop/pubspec.yaml`: declare `scholarbird_domain` directly though unused directly in `apps/*/lib/main.dart` / `app/` (only `web` uses `UserRole` and `AuthSessionUser` in `router` — actually `router` in all 3 apps uses `scholarbird_domain`, which IS used!).
  - `apps/desktop/pubspec.yaml`: declares `file_picker: 8.1.2`, unused in `apps/desktop/lib/`.
- **Platform Plugin & Native Runner Checks:**
  - `apps/mobile/android/app/build.gradle.kts` still uses `applicationId = "com.example.scholarbird"`, debug signingConfig on `release`, and `id("kotlin-android")` triggering Flutter's Built-in Kotlin deprecation warning; `AndroidManifest.xml` has `android:usesCleartextTraffic="true"`.
  - `apps/mobile/ios/Runner/` has no `GoogleService-Info.plist` (relies on Dart `MobileBootstrap.firebaseOptions`).
  - `apps/desktop/windows/flutter/generated_plugins.cmake` lacks `cloud_functions` (handled cleanly via `CrossPlatformFunctionsGateway` REST fallback).
  - `apps/desktop/linux/flutter/generated_plugins.cmake` lacks all Firebase plugins (partially handled; blocked by Critical-03).
  - Duplicate root runner directories (`android/`, `ios/`, `web/`, `windows/`, `linux/`, `macos/`) and root `lib/` remain present alongside `apps/` and `packages/`.

---

## 6. Prioritized Next 20 Engineering Tasks

See also [docs/TECHNICAL_DEBT.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/TECHNICAL_DEBT.md) and [docs/PRODUCTION_READINESS_CHECKLIST.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/PRODUCTION_READINESS_CHECKLIST.md).

1. **Fix `FirebaseCommunityRepository` & `firestore.rules` schema mismatch** (`createdBy`, `content`, `authorRole`, `likes`/`comments`, student `'pending'` post creation + like/comment rules).
2. **Resolve missing `submitContentReport` mismatch** (implement Cloud Function or direct validated write matching `firestore.rules`).
3. **Add `.where('isHidden', isEqualTo: false)` and `.where('is_published'/'isPublished', isEqualTo: true)`** in `FirebaseScholarshipRepository` & `FirebaseKnowledgeRepository` so queries never fail when hidden/draft docs exist.
4. **Fix `FirestoreMappers.scholarshipFromMap`** to read `isFeatured`, `link`, `sourceUrl`, `amount`, `field`, `minCgpa` emitted by Python scrapers.
5. **Lock `users/{uid}` `freeApplicationsLeft` on client update and block client writes to `users/{uid}/payments/*`** in `backend/firebase/firestore.rules`.
6. **Complete `LinuxFirebaseRestAdapter` write/delete/collectionGroup support** and route all `packages/data` repositories through a platform-agnostic Firestore datasource interface.
7. **Migrate `DocumentsService`, `ProfileImageService`, and `SupabaseStorageService` into `packages/data`** and wire Document Vault + Profile Avatar upload in `packages/presentation`.
8. **Migrate `EditProfileScreen`, `AcademicProfileScreen`, `ScholarshipPreferencesScreen`, and `SavedScholarshipsScreen` into `packages/presentation`**, matching legacy functionality.
9. **Migrate `SopGeneratorScreen` (with `PdfExportService` export), `ProfileAnalysisScreen`, and streamed `ChatScreen` (with `ChatHistoryStore`) into `packages/presentation/ai_hub`**.
10. **Enforce `EmailVerificationView` and wire `OnboardingView` + `NotificationsView` (`UnreadNotificationBell`)** across all 3 app routers.
11. **Expand `AdminConsoleView`** with Analytics, Activity Logs, Scholarship Add/Edit/Hide, Moderator Promote/Suspend/Reinstate, Notification Broadcasts, Mentor/Journey/Resource CRUD, and System Health.
12. **Expand `ModeratorWorkspaceView`** with Support Tickets, Contact Messages, My Activity, Reference Points/Mentor/Scholarship moderation, and full Report Action validation dialog.
13. **Wire Mentor Free Call booking & Review submission** in `packages/presentation/mentor`.
14. **Migrate `lib/services/admin_cloud_functions.dart` & `lib/services/pdf_download_web.dart`** (or retire legacy `lib/` after migrating all remaining tests cleanly to `packages/*`).
15. **Resolve the `lib/ai_hub/services/gemini_service.dart:111:56` warning and 230 workspace `info` lints** so `flutter analyze packages apps` exits `0`.
16. **Install Visual Studio C++ Desktop workload** on Windows CI/build host and verify `cd apps/desktop && flutter build windows`.
17. **Deploy updated `backend/firebase/firestore.rules`, `firestore.indexes.json`, and `functions` (`aiGenerate` + `pro_six_months`)**, and configure `GEMINI_API_KEY` secret in Firebase Functions.
18. **Harden Android release configuration** (`applicationId`, release keystore signing, remove `usesCleartextTraffic="true"`, move local service-account JSON out of `android/app/`).
19. **Replace `grantPremiumDemo` with real server-verified SSLCommerz / Stripe / App Store / Play Billing receipts** (or clearly isolate demo activation behind non-production flavor flags).
20. **Add `integration_test/` suites and Firestore Emulator rules tests** in CI alongside Web/Android/Windows/Linux build matrix.
