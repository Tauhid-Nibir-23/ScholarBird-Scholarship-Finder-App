# ScholarBird — End-to-End Functional QA Report

**Execution Date:** 2026-12-02  
**Target Branch:** `feat/three-platform-migration`  
**Firebase Project:** `scholarbird-6b7f3`  

---

## 1. Test Environment & Platform Execution Scope

| Platform / Runtime | Availability on Build Host | Execution Type Performed |
| --- | --- | --- |
| **Flutter Unit & Widget Test VM** | Installed (`Flutter 3.44.2`, `Dart 3.12.2`) | Full execution (`120` automated unit, widget, rules-contract & stateful E2E journey tests at Mobile `390x844`, Web `1280x800`, and Desktop `1366x768` viewports). |
| **Web (`apps/web`)** | Chrome `158` & Edge `158` installed | Real `flutter build web --no-pub` build (`45.0s`) + Wasm dry run pass + Web `1280x800` widget E2E execution. |
| **Android (`apps/mobile`)** | Android SDK `36.1.0`, OpenJDK `21`; **no emulator/device (`adb: None`)** | Real `flutter build apk --debug --no-pub` build (`28.3s`) + Mobile `390x844` widget E2E execution (`NavigationBar` + `Drawer`). Live on-device APK UI driving could not run because no Android emulator or `adb` device is configured. |
| **Windows Desktop (`apps/desktop`)** | Windows `11`; **Visual Studio C++ Desktop workload missing** | Native EXE compilation blocked (`Unable to find suitable Visual Studio toolchain`). Desktop `1366x768` persistent-sidebar & shortcut E2E widget tests passed; REST `FunctionsGateway` tested with HTTP mocks. |
| **Linux / macOS / iOS** | Not hosted on Windows 11 | Native builds not executed on host. |
| **Firebase Emulators** | Firebase CLI `15.25.0`, **no cached emulator binaries (`NO_CACHED_EMULATORS`)** | Backend Cloud Functions syntax verified (`node --check`), rules/exports contract tests verified (`backend_rules_and_functions_contract_test.dart`), Python backend verified against SQL/unit fixtures (`111 passed`). Live Firebase Emulator UI/rules runtime execution was not available offline. |

---

## 2. Final Verification Summary

| Suite / Command | Result | Exact Metrics |
| --- | --- | --- |
| `flutter test` | **PASSED** | `120 / 120 passed` (`0` failed, `0` skipped) |
| `python -m pytest backend/tests -q` | **PASSED** | `111 passed, 84 warnings` in `12.11s` |
| `node --check backend/firebase/functions/index.js` | **PASSED** | Exit code `0` (`FUNCTIONS_CHECK=0`) |
| `flutter analyze --no-fatal-infos` | **PASSED** | Exit code `0`, `0` errors, `0` warnings (`info` lints remain) |
| `cd apps/web && flutter build web --no-pub` | **PASSED** | Built `apps/web/build/web` in `45.0s`; Wasm dry run succeeded |
| `cd apps/mobile && flutter build apk --debug --no-pub` | **PASSED** | Built `apps/mobile/build/app/outputs/flutter-apk/app-debug.apk` in `28.3s` |
| `cd apps/desktop && flutter build windows --no-pub` | **BLOCKED (Toolchain)** | Exit code `1` (`Unable to find suitable Visual Studio toolchain`) |

---

## 3. End-to-End Test Coverage by User Journey

1. **Journey A — Authentication ([end_to_end_user_journeys_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/qa/end_to_end_user_journeys_test.dart)):**
   - Verified student signup defaults strictly to `UserRole.student` (`'user'`) with zero self-assigned moderator/admin UI controls.
   - Verified invalid password / unknown user produces human-friendly error copy rather than raw Firebase exception stack strings.
   - Verified role-mismatch check signs user out when signing into Admin or Moderator chooser with a Student account.
   - Verified suspended/banned accounts are blocked and signed out both on active login (`LoginView`) and restored sessions (`RoleAuthGate` shared by Mobile, Web, and Desktop routers).
2. **Journey B — Scholarship Discovery ([scholarship_views.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/presentation/lib/scholarship/scholarship_views.dart)):**
   - Verified `FilterScholarshipsUseCase` filters across search query, Country, Degree, and Subject (`field`).
   - Reproduced and fixed horizontal `RenderFlex` overflow (`124px` / `25px` / `150px`) in discovery dropdown filters (`isExpanded: true`).
   - Verified stream error recovery (`Retry` button reloads catalogue cleanly after simulated network outage).
   - Verified pagination (`25` items -> renders `20` + `"Load More (5 remaining)"` -> expands to `25`) and Saved bookmark toggle (`FilterChip` + detail AppBar icon).
3. **Journey C — Application Tracking & Stats:**
   - Verified status reconciliation (`accepted` / `approved` / `awarded` -> `Accepted / Approved` metric in `AdminConsoleView`), timestamp fallback (`appliedAt` / `appliedDate` / `submittedAt` / `createdAt`), and student `IN_PROGRESS` -> `SUBMITTED` workflow in `ApplicationDetailView`.
4. **Journey D — AI Features:**
   - Verified `AiAdvisorView` gates free users with `"Unlock AI Top Matches (Pro)"` -> `Upgrade` prompt, while backend `aiGenerate` enforces prompt presence, `32,000`-char cap, Pro entitlement check (`assertAiEntitlementAndRateLimit`), and `20 req/min` rate limit.
5. **Journey E — Community:**
   - Verified free users receive upgrade prompt on **New Post**; Pro students create `'pending'` posts; authors see Edit & Delete controls on own posts only; Moderator workspace approves/rejects pending posts; `firestore.rules` + `FirebaseCommunityRepository` schema keys aligned (`createdBy`, `content`, `authorRole`, `likes`, `comments`).
6. **Journey F — Subscription & Billing:**
   - Verified expired `SubscriptionInfo` evaluates `isPremium == false`, Payment History renders `PaymentRecord` entries, `pro_six_months` is supported in both client & `PREMIUM_PLANS`, and **Cancel / Downgrade to Free** updates user state via `cancelSubscription`.
7. **Journey G — Mentor Marketplace:**
   - Verified `MentorCommissionCalculator` (`15%` platform fee / `85%` mentor payout), booking confirmation breakdown, `premiumOnly` mentor access gate (`Pro Mentor Access` dialog for free users), and `My Bookings` cancellation lifecycle.
8. **Journey H — Admin & Moderator:**
   - Verified Admin Scholarships CRUD dialog (Create/Edit/Hide/Delete), User role/suspension actions (`setUserRole`, `suspendUser`, `reinstateUser`), and Moderator `Review` dialog wired through `ModerationActionRunner.validate` -> `applyModerationAction`.
   - Fixed missing Cloud Function `submitContentReport` in `backend/firebase/functions/index.js`.
