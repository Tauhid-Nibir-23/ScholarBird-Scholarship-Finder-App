# ScholarBird — Three-Platform Migration & Hardening Summary

**Date:** 2026-11-24  
**Firebase Project:** `scholarbird-6b7f3` (preserved)  
**Primary Branch:** `feat/three-platform-migration` (safety backups: `migration-working-backup`, `migration-head-backup`)

## 1. Security & Phase-1 Bug Fixes Completed
- **Backend Python Scrapers Protected & Restored:** Restored `backend/` Python modules and verified `python -m pytest backend/tests` (111 passed).
- **Moderator Self-Signup Blocked:**
  - Updated `backend/firebase/firestore.rules` so `isSelfAssignableRole(role)` strictly permits `'user'` and `users/{userId}` `create` blocks self-assignment of `isAdmin`, `isModerator`, `suspended`, `premium`, and non-`'free'` `subscriptionStatus`.
  - Updated `lib/screens/auth/signup_screen.dart`, `lib/screens/auth/login_screen.dart`, and `packages/presentation/lib/auth/auth_views.dart` so public signup only registers Student (`'user'`) accounts.
- **Client-Side Secret Exposure Removed:**
  - Removed `- .env` asset bundling and `flutter_dotenv` from `pubspec.yaml`, all app `pubspec.yaml` files, `lib/main.dart`, `lib/services/supabase_config.dart`, `lib/admin/settings_page.dart`, and `lib/ai_hub/services/gemini_service.dart`.
  - Added `aiGenerate` Firebase v2 `onCall` proxy in `backend/firebase/functions/index.js` backed by `defineSecret('GEMINI_API_KEY')` with health probe (`action: 'status'`) and `gemini-3.5-flash` -> `gemini-3.5-flash-lite` fallback.
- **AI History Firestore Rule:** Added explicit `match /aiHub/{hubDoc}/items/{itemId}` allow rule for `ownsUser(userId) || isAdmin()` in `backend/firebase/firestore.rules`.
- **Subscription Gaps Closed:**
  - Added `pro_six_months` (`durationDays: 180`, `'Pro 6 Months'`) to `PREMIUM_PLANS` in `backend/firebase/functions/index.js`.
  - Gated AI top scholarship recommendations behind `SubscriptionScope` / `PremiumGuard.promptUpgrade` in `lib/screens/ai_advisor/ai_advisor_screen.dart` and `packages/presentation/lib/ai_hub/ai_hub_views.dart`.
  - Wired `ManageSubscriptionScreen` and `ManageSubscriptionView` to stream `users/{uid}/payments`.
- **Application Status & Timestamp Consistency:** Reconciled `'accepted'`, `'approved'`, and `'awarded'` via `ApplicationStatus.isApprovedLike` and unified date fallback across `appliedAt`, `appliedDate`, `submittedAt`, and `createdAt`.
- **UTF-8 Mojibake Cleanup:** Normalized and fixed all mojibake strings across `lib/` and `backend/firebase/firestore.rules`.

## 2. Three-Platform Layered Workspace
- `packages/domain` (`scholarbird_domain`): Pure Dart entities, repository contracts, and use cases with zero Flutter/Firebase/Supabase/Gemini imports.
- `packages/core` (`scholarbird_core`): App configuration, route & collection constants, typed errors, retry helper, responsive breakpoints, `ScholarBirdAssets` runtime asset resolver, and `ScholarBirdScope` DI.
- `packages/design_system` (`scholarbird_design_system`): ScholarBird Blue & White Material 3 theme tokens and `ScholarBirdAdaptiveShell`.
- `packages/data` (`scholarbird_data`): Firestore/Auth/Subscription/Community/Mentor/Knowledge/Moderation repositories, `CloudAiRepository`, `CrossPlatformFunctionsGateway` (native SDK + HTTPS `onCall` wire protocol fallback for Windows/Linux), `LinuxFirebaseRestAdapter`, and `PdfExportService` (`package:web` + `Printing`).
- `packages/presentation` (`scholarbird_presentation`): Shared auth, discovery, applications, community, subscriptions, AI hub, mentors, profile, admin, and moderator screens using only domain/core/design_system.
- `apps/mobile`, `apps/web`, `apps/desktop`: Platform-tailored entry points, bootstraps, routers, and shells sharing `packages/*`.

## 3. Observed Verification Results
- `flutter analyze packages apps`: Exited cleanly with 0 errors and 0 warnings.
- `flutter test`: **108/108** tests passed (existing feature/rules/moderator tests + new `test/architecture/` tests).
- `node --check backend/firebase/functions/index.js`: Exit code `0`.
- `python -m pytest backend/tests -q`: **111 passed**.
- `cd apps/web && flutter build web --no-pub`: **Succeeded** (`build/web`).
- `cd apps/mobile && flutter build apk --debug --no-pub`: **Succeeded** (`build/app/outputs/flutter-apk/app-debug.apk`).
- `cd apps/desktop && flutter build windows --no-pub`: Failed locally because Visual Studio C++ Desktop workload is not installed on the build host (`Unable to find suitable Visual Studio toolchain`). Linux/macOS/iOS native binaries require their respective OS toolchains.
