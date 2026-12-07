# ScholarBird — Production Readiness Checklist

**Audit Date:** 2026-12-02  
**Target Environments:** Mobile (Android / iOS), Web (Firebase Hosting), Desktop (Windows / Linux / macOS)  
**Overall Readiness Status:** **NOT PRODUCTION-READY** — Blockers exist in security rules parity, Cloud Function deployment (`aiGenerate`, `pro_six_months`, `submitContentReport`), legacy feature migration, billing verification, and desktop toolchain/Linux REST parity.

---

## 1. Security & Secrets

| Item | Status | Notes / Verification Method |
| --- | --- | --- |
| `.env` excluded from Git and Flutter client asset bundles | **PASS** | Verified in `.gitignore` and all `pubspec.yaml` files + `layered_architecture_test.dart`. |
| Gemini API key moved server-side behind `aiGenerate` Cloud Function | **PARTIAL** | Code implemented in `backend/firebase/functions/index.js`; **must run `firebase functions:secrets:set GEMINI_API_KEY` and `firebase deploy --only functions`**. |
| Moderator/Admin self-signup disabled in UI & Firestore Rules | **PASS** | Enforced in `firestore.rules`, `signup_screen.dart`, `SignUpView`, and asserted in `admin_applications_rules_test.dart`. |
| `users/{uid}` prevents free users modifying `freeApplicationsLeft` | **FAIL** | Missing from `affectedKeys().hasAny([...])` in `backend/firebase/firestore.rules:184-197`. |
| `users/{uid}/payments/*` restricted from client writes | **FAIL** | Generic `{subcollection}` catch-all at `firestore.rules:228-232` permits owner writes. Add explicit read-only rule. |
| Firebase Emulator test suite verifying `firestore.rules` dynamically | **MISSING** | Current `admin_applications_rules_test.dart` inspects rule text statically; add `@firebase/rules-unit-testing` CI job. |
| Android `usesCleartextTraffic="true"` removed & release keystore configured | **FAIL** | `apps/mobile/android/app/src/main/AndroidManifest.xml:8` enables cleartext; `build.gradle.kts:39` signs release with debug key. |
| Production Android `applicationId` & iOS `GoogleService-Info.plist` | **FAIL** | Android still uses `com.example.scholarbird`; iOS `GoogleService-Info.plist` absent. |
| Supabase bucket RLS policies reviewed & documented in repo | **UNVERIFIED** | Managed in Supabase dashboard; no SQL/migration file in repository to verify bucket access policies. |
| Unauthenticated `contact_messages` spam protection (App Check / rate limit) | **FAIL** | `firestore.rules:428` allows unauthenticated `create: if true`. |

---

## 2. Backend & Infrastructure

| Item | Status | Notes / Verification Method |
| --- | --- | --- |
| `backend/firebase/firestore.rules` & `firestore.indexes.json` deployed | **PENDING DEPLOY** | Updated locally (`aiHub`, signup hardening); must deploy after resolving `community_posts`/`payments`/`freeApplicationsLeft` gaps. |
| `backend/firebase/functions/index.js` syntax & v2 exports verified | **PARTIAL** | `node --check` passed; **`submitContentReport` missing** vs `packages/data` call. Deploy `aiGenerate` & `grantPremiumDemo` (`pro_six_months`). |
| Python scrapers & Firestore uploader verified | **PASS** | `python -m pytest backend/tests` -> `111 passed`. Align `FirestoreMappers.scholarshipFromMap` with scraper fields (`isFeatured`, `link`, `field`, `minCgpa`). |

---

## 3. Cross-Platform Feature & Build Readiness

| Platform / Gate | Status | Notes / Action Required |
| --- | --- | --- |
| **Web (`apps/web`)** | **PARTIAL PASS** | `flutter build web --no-pub` succeeded (`49.8s`). Needs full legacy feature migration (`Documents`, `EditProfile`, `SOP/PDF`, `Admin/Moderator` tools), URL sync, and `firebase deploy --only hosting`. |
| **Android (`apps/mobile`)** | **PARTIAL PASS** | `flutter build apk --debug --no-pub` succeeded (`36.0s`). Needs release keystore signing, `applicationId` update, and migrated legacy student/vault/AI screens. |
| **iOS (`apps/mobile`)** | **UNVERIFIED** | Requires macOS + Xcode + `GoogleService-Info.plist` + Apple Developer provisioning profile. |
| **Windows (`apps/desktop`)** | **BLOCKED LOCALLY** | `flutter build windows` failed (`Visual Studio C++ toolchain missing`). Functions REST fallback (`CrossPlatformFunctionsGateway`) implemented cleanly. |
| **Linux (`apps/desktop`)** | **BLOCKED (INCOMPLETE)** | `LinuxFirebaseRestAdapter` only covers Auth & partial reads; all Firestore write/bookmark/community/subscription/application repos fail until REST CRUD datasource is completed. |
| **macOS (`apps/desktop`)** | **UNVERIFIED** | Runner + plugins present, requires macOS + Xcode build verification. |

---

## 4. Quality Assurance, Observability & Release Gates

| Gate | Status | Notes / Verification Method |
| --- | --- | --- |
| `flutter analyze packages apps` | **FAILS EXIT CODE 1** | `0` errors/warnings, **230 `info` lints** cause exit code `1`; `lib/ai_hub/services/gemini_service.dart:111` has **1 warning**. Clean before enabling CI blocking check. |
| Unit & Widget Tests (`flutter test`) | **PASS (108/108)** | Passes cleanly, though needs coverage expanded for `LinuxFirebaseRestAdapter`, migrated feature parity, and community rules alignment. |
| Integration Tests (`integration_test/`) | **MISSING** | No E2E `integration_test/` suite exists yet. |
| Crashlytics / Analytics / Monitoring | **MISSING** | `AppLogger` prints only in `kDebugMode`; no production crash/error telemetry (e.g. Firebase Crashlytics / Sentry) wired in `apps/`. |
| Billing / Monetization Integrity | **DEMO ONLY** | `grantPremiumDemo` must be disabled or gated out of production and replaced with verified payment gateway / store webhooks. |
| Legal / Compliance (`Privacy Policy`, `Terms`, Data Deletion) | **MISSING** | Account deletion workflow & public privacy policy links should be verified in `StudentProfileView` prior to Play Store / App Store submission. |

---

## 5. Minimum Release Blocker Sign-Off Criteria

Before shipping **any** production build to students:
1. Resolve Critical-01 (`community_posts` & `journey_posts`/`reference_resources` query/rules), Critical-02 (`submitContentReport`), TD-06 (scraper fields), and TD-07 (`freeApplicationsLeft` + `payments` rules + `isHidden` query filters).
2. Migrate remaining student core features (`EditProfile`, `AcademicProfile`, `Document Vault` upload, `SOP/ProfileAnalysis/Chat`, `Notifications`, `SavedScholarships`, `EmailVerification`) and Admin/Moderator full consoles into `packages/presentation`.
3. Set `GEMINI_API_KEY` secret and deploy `backend/firebase/firestore.rules`, `firestore.indexes.json`, and `backend/firebase/functions`.
4. Replace or disable `grantPremiumDemo` in production builds.
5. Make `flutter analyze packages apps` exit `0` and pass CI builds on Mobile (Android signed AAB + iOS IPA), Web, and Desktop (Windows/macOS/Linux).
