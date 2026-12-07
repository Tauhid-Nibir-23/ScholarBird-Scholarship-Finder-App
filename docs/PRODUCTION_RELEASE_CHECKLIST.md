# ScholarBird — Production Release Checklist & Honest Readiness Report

**Release Baseline Version:** `1.0.0+1` (`apps/*/pubspec.yaml`)  
**Firebase Project:** `scholarbird-6b7f3` (`us-central1`)

---

## 1. Pre-Release Automated Verification Gate

| Gate | Command / Pipeline | Observed Status |
| --- | --- | --- |
| Source Formatting | `dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test` | **PASS** (`94` files, `FORMAT_CHECK=0`) |
| Static Analysis | `flutter analyze --no-fatal-infos --no-pub packages apps` | **PASS** (`0` errors, `0` warnings) |
| Flutter Unit & Widget Tests | `flutter test --no-pub` | **PASS** (`157 / 157` passed) |
| Functions JS Syntax & Security/AI Suite | `node --check` + `node --test backend/firebase/functions/security.test.js` | **PASS** (`11 / 11` passed, `118.18ms`) |
| Python Scrapers Suite | `python -m pytest backend/tests -q` | **PASS** (`111 / 111` passed, `13.18s`) |
| Secret & Gitignore Audit | Verified `key.properties`, `*.jks`, `google-services.json`, `.env` ignored cleanly | **PASS** |
| CI Workflows Configured | `.github/workflows/ci.yml` + manual-only `.github/workflows/release.yml` | **PASS** |

---

## 2. Platform Release Readiness Matrix

| Platform | Readiness State | Built / Verified Here | Remaining Manual / Environment Gates |
| --- | --- | --- | --- |
| **Web (`apps/web`)** | **Ready for Preview & Approval** | Yes (`flutter build web --release --dart-define-from-file=../../config/env/production.json` exited `0` in `54.1s`; `firebase.json` headers & SPA rewrites verified) | Configure Firebase Functions secrets (`GEMINI_API_KEY`, `SSLCOMMERZ_*`), deploy preview channel first, obtain approval for live Hosting deploy |
| **Android (`apps/mobile`)** | **Conditionally Ready (Needs Upload Keystore)** | Yes — unsigned release APK (`58,153,705` B) & AAB (`58,167,393` B) compiled with R8 minify, resource shrinking, ProGuard rules, and `usesCleartextTraffic=false` | Supply real Play upload keystore (`key.properties` or `ANDROID_KEYSTORE_*` CI secrets) with `-P requireReleaseSigning=true`; accept Android SDK licenses locally; confirm final Play Store `applicationId` |
| **Windows Desktop (`apps/desktop`)** | **Blocked Locally (Needs Visual Studio C++ Runner)** | Runner metadata (`Runner.rc`), icon, and Inno Setup script (`scholarbird_setup.iss`) prepared; native `flutter build windows --release` exited `1` (`Visual Studio` / C++ workload not installed locally) | Execute `build-windows` / `release-windows` on GitHub Actions `windows-latest` or a workstation with Visual Studio 2022 (`Desktop development with C++`) + Inno Setup 6 + Authenticode code signing |
| **Linux / macOS Desktop** | **Documented (Unbuilt on Windows Host)** | Cross-platform Dart code passes `flutter analyze` & `flutter test` | Run native Linux/macOS release builds on respective target OS hosts per `docs/DEPLOYMENT_GUIDE.md` |

---

## 3. Go / No-Go Sign-Off Checklist (Operator Action Required)

- [ ] Firebase Functions secrets set: `GEMINI_API_KEY`, `SSLCOMMERZ_STORE_ID`, `SSLCOMMERZ_STORE_PASSWORD` (`SSLCOMMERZ_IS_SANDBOX=false` for live billing, `ALLOW_DEMO_UPGRADES=false`)
- [ ] Latest `firestore.rules` and `firestore.indexes.json` deployed to `scholarbird-6b7f3`
- [ ] Supabase Storage RLS policies (`backend/supabase/storage_policies.sql`) active
- [ ] Android release keystore configured out-of-band & verified with `-P requireReleaseSigning=true`
- [ ] Windows `.exe` + `ScholarBird-Setup-1.0.0-x64.exe` built and tested on a clean Windows VM/CI `windows-latest` runner
- [ ] Preview deployment on Firebase Hosting verified prior to live rollout
- [ ] Explicit human approval obtained before running any production deploy
