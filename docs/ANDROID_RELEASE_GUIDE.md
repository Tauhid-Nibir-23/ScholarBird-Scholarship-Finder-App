# ScholarBird — Android Production Release Guide

**Target:** `apps/mobile` (`com.example.scholarbird`)  
**Artifacts:** Signed Android App Bundle (`.aab`) for Google Play and split/universal APKs for verified side-loading.

---

## 1. Gradle & Security Configuration Summary

Configured in `apps/mobile/android/app/build.gradle.kts`, `AndroidManifest.xml`, `proguard-rules.pro`, and `network_security_config.xml`:
- **Versioning:** Driven from `apps/mobile/pubspec.yaml` (`version: 1.0.0+1` -> `versionName` + `versionCode`). Increment `+<buildNumber>` before every Play Store upload.
- **Minification & Resource Shrinking:** `isMinifyEnabled = true` and `isShrinkResources = true` enabled on `release` with Flutter + Firebase + Play Services ProGuard keep rules in `apps/mobile/android/app/proguard-rules.pro`.
- **Cleartext HTTP Blocked in Release:** `usesCleartextTraffic` resolves to `false` in `release` (`true` in `debug`), and `network_security_config.xml` enforces `<base-config cleartextTrafficPermitted="false">`.
- **Application ID Notice:** Currently configured as `com.example.scholarbird` to match `apps/mobile/android/app/google-services.json`. Before first public Google Play Store listing, register your final unique reverse-domain ID (e.g., `com.scholarbird.app`) in Firebase Console, replace `google-services.json` (gitignored), and update `namespace` + `applicationId` in `build.gradle.kts`.

---

## 2. Signing Setup (Never Commit Keys or Passwords)

### Option A: Local `key.properties` (Gitignored)
1. Generate an upload keystore outside the repository:
   ```bash
   keytool -genkey -v -keystore ~/scholarbird-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias scholarbird-upload
   ```
2. Copy `apps/mobile/android/key.properties.example` to `apps/mobile/android/key.properties` (already ignored by `.gitignore`) and fill in `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.

### Option B: CI / Environment Variables
Set the following environment variables / GitHub Actions secrets in the protected `production` environment:
- `ANDROID_KEYSTORE_B64` (base64-encoded `.jks` file)
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`
- `ANDROID_GOOGLE_SERVICES_JSON_B64`

Gradle reads `SCHOLARBIRD_KEYSTORE_PATH`, `SCHOLARBIRD_KEYSTORE_PASSWORD`, `SCHOLARBIRD_KEY_ALIAS`, and `SCHOLARBIRD_KEY_PASSWORD` automatically.

---

## 3. Building Verified Release Artifacts

Run **signed** Play Store builds (enforces signing gate via `-P requireReleaseSigning=true`):
```bash
cd apps/mobile
flutter build appbundle --release \
  --android-project-arg requireReleaseSigning=true \
  --dart-define-from-file=../../config/env/production.json

flutter build apk --release --split-per-abi \
  --android-project-arg requireReleaseSigning=true \
  --dart-define-from-file=../../config/env/production.json
```

### Observed Build Status on Current Workstation
- Unsigned-for-store (`debug` fallback) verification builds completed cleanly:
  - `flutter build apk --release --dart-define-from-file=../../config/env/production.json` -> `app-release.apk` (`58,153,705` bytes / `55.5 MB`, `179.1s`)
  - `flutter build appbundle --release --dart-define-from-file=../../config/env/production.json` -> `app-release.aab` (`58,167,393` bytes / `55.5 MB`, `18.6s`, icon font tree-shaken `99.1%`)
- **Action Required Before Play Store Release:** Provide real upload keystore (`key.properties` or CI secrets) and accept Android SDK licenses (`flutter doctor --android-licenses` reported unaccepted licenses on this host).
