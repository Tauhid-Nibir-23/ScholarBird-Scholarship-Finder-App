# ScholarBird — Multi-Platform Deployment & Release Architecture Guide

**Project:** ScholarBird (`scholarbird-6b7f3`) — *Fly Towards Your Future*  
**Architecture:** Flutter & Dart Pub Workspace (`apps/mobile`, `apps/web`, `apps/desktop`, `packages/*`)

---

## 1. Environment Separation (`development` / `testing` / `production`)

ScholarBird separates runtime environments via compile-time `--dart-define-from-file` JSON configs and Firebase Secrets Manager—never bundling private secrets inside client binaries.

| Tier | Config File | `APP_ENV` | `ENABLE_DEMO_FEATURES` | Target Use |
| --- | --- | --- | --- | --- |
| Development | `config/env/development.json` | `development` | `true` | Local engineering & emulator work |
| Testing | `config/env/testing.json` | `testing` | `true` | Automated CI builds & QA verification |
| Production | `config/env/production.json` | `production` | `false` | Controlled release builds & live hosting |

Client code reads configuration in `packages/core/lib/config/app_config.dart` (`AppConfig.fromEnvironment`, `FirebaseClientConfig`, `SupabaseConfig`):
- Optional `--dart-define` overrides when targeting separate Firebase or Supabase instances:
  - `FIREBASE_PROJECT_ID`, `FUNCTIONS_REGION`, `FIREBASE_WEB_API_KEY`, `FIREBASE_AUTH_DOMAIN`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_APP_ID`
  - `SUPABASE_URL`, `SUPABASE_ANON_KEY` (**never** pass `service_role` keys to client builds)

### Server-Side Secrets (Firebase Cloud Functions & Scrapers)
Configure server secrets out-of-band before deploying Cloud Functions:
```bash
firebase functions:secrets:set GEMINI_API_KEY
firebase functions:secrets:set SSLCOMMERZ_STORE_ID
firebase functions:secrets:set SSLCOMMERZ_STORE_PASSWORD
```
Also verify production environment parameters:
- `ALLOW_DEMO_UPGRADES=false` in Cloud Functions production runtime
- `ADMIN_EMAILS` configured intentionally (never commit personal service account JSON files; template lives in `.env.example`)

---

## 2. Backend Deployment (Manual Approval Required)

Do **not** deploy backend infrastructure from ordinary feature branches. When ready for an approved production deploy:

1. Deploy Firestore rules & composite indexes:
   ```bash
   firebase deploy --only firestore:rules,firestore:indexes --project scholarbird-6b7f3
   ```
2. Deploy Cloud Functions (v2 `onCall` + HTTP functions):
   ```bash
   firebase deploy --only functions --project scholarbird-6b7f3
   ```
3. Run Supabase storage RLS policies from `backend/supabase/storage_policies.sql` in the Supabase SQL Editor.

---

## 3. Linux & macOS Desktop Build Instructions

The `apps/desktop` target supports Linux and macOS cleanly (`LinuxFirebaseRestAdapter` handles Auth + Firestore on Linux where FlutterFire C++ plugins are unavailable).

### Linux (`x64`)
Prerequisites on Ubuntu/Debian: `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev`, `liblzma-dev`.
```bash
flutter config --enable-linux-desktop
flutter pub get
cd apps/desktop
flutter build linux --release --dart-define-from-file=../../config/env/production.json
```
Output bundle directory: `apps/desktop/build/linux/x64/release/bundle/`.  
Verify locally before distributing (not executed on Windows workstation).

### macOS (`universal` / `arm64` / `x64`)
Prerequisites on macOS: Xcode + CocoaPods installed (`sudo gem install cocoapods`), Apple Developer ID certificate for distribution outside the App Store.
```bash
flutter config --enable-macos-desktop
flutter pub get
cd apps/desktop
flutter build macos --release --dart-define-from-file=../../config/env/production.json
```
Output app bundle: `apps/desktop/build/macos/Build/Products/Release/ScholarBird.app`.  
For external distribution, codesign with Developer ID and notarize via `xcrun notarytool submit` (must be run on a macOS host).

---

## 4. CI/CD Workflows

- **Continuous Integration (`.github/workflows/ci.yml`)**: Runs on `push` (`main`, `feat/*`) and PRs to `main`:
  - Dart formatting check (`dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test`)
  - Static analysis (`flutter analyze --no-fatal-infos packages apps`)
  - Full Flutter suite (`flutter test`)
  - Cloud Functions syntax + security/telemetry test (`node --check`, `node --test`)
  - Python scraper test suite (`pytest backend/tests -v`)
  - Web, Android, and Windows (`windows-latest`) release verification builds (**no production deploy**)
- **Controlled Production Release (`.github/workflows/release.yml`)**: Manual `workflow_dispatch` only, guarded by typing `DEPLOY_PRODUCTION`, protected `production` GitHub environment approval, and `verify-before-release` checks.
