# ScholarBird — Three-Platform Transformation Roadmap

> **Document Classification Note:** Combines **Verified Current Capabilities & Platform Gaps** with the **Proposed Phased Architecture & Roadmap** to deliver ScholarBird across **Mobile (Android & iOS)**, **Web**, and **Desktop (Windows, Linux, macOS)** without breaking existing features.

---

## 1. Platform Suitability Assessment: Is Flutter Right for All Three Platforms?

### Verdict: **Yes — Flutter + Dart is the optimal unified choice, with targeted platform adapters for Desktop Firebase/Functions.**

#### Why Flutter Fits ScholarBird
1. **90%+ Already Built in Flutter:** All domain models, 14 Cloud Functions integrations, AI Hub flows, Admin Console (`>= 900px` responsive), Moderator Shell (`>= 900px` responsive), Supabase file uploaders (`Uint8List` byte-based), and PDF generation already run in Dart/Flutter.
2. **Design Alignment:** ScholarBird's clean Blue & White Material 3 educational UI (`ScholarBirdTheme` / `AppColors`) renders crisply across Android, iOS, CanvasKit/Skwasm Web, Windows, macOS, and Linux without needing 3D or OS-native gimmicks.
3. **Shared Auth & Data Sync:** A single user account syncs bookmarks, profile completion, uploaded documents, AI SOP drafts, and application checklists in real time across phone, browser, and desktop.

#### Critical Platform Constraints We Must Engineer Around (Verified)
1. **Firebase on Windows & Linux Desktop:**
   - **Windows:** `firebase_core`, `firebase_auth`, and `cloud_firestore` are registered in `windows/flutter/generated_plugins.cmake`, **but `cloud_functions` has no Windows native plugin**.
   - **Linux:** Official FlutterFire (`firebase_core`, `firebase_auth`, `cloud_firestore`, `cloud_functions`) **has no official native Linux desktop plugin**.
   - **Solution:** Introduce thin repository/gateway interfaces (`AuthGateway`, `DatabaseGateway`, `FunctionsGateway`) where:
     - **Android, iOS, Web, macOS** use the official FlutterFire SDKs directly (zero change to existing behavior).
     - **Windows** uses FlutterFire for Auth/Firestore + a lightweight HTTPS Callable REST client (`http` POST to `https://us-central1-scholarbird-6b7f3.cloudfunctions.net/<fnName>` with `Authorization: Bearer <idToken>`) for Cloud Functions!
     - **Linux** uses `firedart` (pure-Dart Firebase Auth + Firestore REST/gRPC client) + the same HTTPS Callable REST client for Cloud Functions (or runs via PWA/Electron/Web wrapper if offline Firestore persistence is required).
2. **`lib/firebase_options.dart` Multi-Platform Config:**
   - Currently returns Web options for all targets. Must be regenerated/updated via `flutterfire configure --project=scholarbird-6b7f3` so Android, iOS, macOS, Web, and Windows each receive their exact `FirebaseOptions`.
3. **Client Secret Protection (Especially on Web & Desktop):**
   - `.env` is currently bundled as a Flutter asset, exposing `GOOGLE_API_KEY` and `SSLCOMMERZ_*` secrets. Gemini calls must be proxied through a Firebase Cloud Function (`aiGenerate` / `aiStream`) before public Web/Desktop distribution, and `.env` must be removed from `pubspec.yaml` `assets:`.

---

## 2. Target Modular Architecture (Safe Incremental Evolution)

Rather than rewriting working screens, we will evolve `lib/` non-destructively by introducing adaptive shells and platform-safe gateways around existing modules:

```text
lib/
├── core/                           # (New) Responsive breakpoints, AdaptiveScaffold, URL router, env/platform guards
├── platform_adapters/              # (New) FunctionsCallableClient (SDK vs HTTPS REST), Linux Firebase adapter,
│                                   #       camera-vs-filepicker guard, package:web PDF saver
├── theme/                          # Unified ScholarBird design tokens (reconciling ScholarBirdColors & AppColors)
├── models/                         # Shared pure-Dart data models (reused 100% across Mobile, Web, Desktop)
├── services/                       # Shared business logic & repositories
├── ai_hub/                         # Shared AI Advisor, SOP Generator, Profile Analysis, Chat
├── screens/                        # Student features (wrapped in AdaptiveStudentShell: BottomNav <900px,
│                                   #   NavigationRail 900-1279px, Persistent Sidebar >=1280px)
├── moderator/                      # Moderator Shell (already adaptive at 900px)
└── admin/                          # Admin Console (already adaptive at 900px)
```

---

## 3. Platform-Specific Experience Plan

### 3.1 Mobile Application (Android & iOS)
- **Navigation:** Bottom Navigation Bar (5 tabs) + Swipe/Button Navigation Drawer (preserving current UX).
- **Capabilities:** Camera + Gallery document/avatar capture, native share sheet for SOP/User Guide PDFs, deep-linking, and release signing (`applicationId` update from `com.example.scholarbird` to `app.scholarbird.mobile`).

### 3.2 Web Application (Desktop & Mobile Browsers)
- **Navigation & URLs:** Migrate top-level routing to declarative URL routing (`go_router` or `onGenerateRoute` with path URLs) so `/scholarships/:id`, `/journey/:id`, `/resources/:id`, `/moderator`, and `/admin` support browser back/forward buttons, refresh recovery, and link sharing.
- **Responsive Student Layout:**
  - `< 600px`: Current mobile layout.
  - `600px – 1024px`: 2-column scholarship/resource grids + `NavigationRail`.
  - `>= 1024px`: Persistent left sidebar (matching Admin/Moderator shells), centered max-width content (`1280px–1440px`), 2–3 column scholarship cards, and side-by-side master-detail or modal drawers for filters.
- **Web Specifics:** Replace legacy `dart:html` in `pdf_download_web.dart` with `package:web` + `dart:js_interop` (Skwasm-ready); configure CORS on Supabase buckets if needed; host via Firebase Hosting (`firebase.json`).

### 3.3 Desktop Software (Windows, Linux, macOS)
- **Window & Input Ergonomics:** Minimum window size (`960x640` default `1280x800`), full mouse-wheel/trackpad scroll physics (`ScrollBehavior` globally supporting `PointerDeviceKind.mouse` and `trackpad`), keyboard shortcuts (`Ctrl/Cmd+K` search focus, `Esc` to close dialogs), hover states, and native OS file-save dialogs (`FilePicker.platform.saveFile`) when exporting generated SOP PDFs.
- **Platform Backend Wiring:**
  - **Windows:** Native FlutterFire (`firebase_core`, `firebase_auth`, `cloud_firestore`) + HTTPS Callable REST wrapper for `functions/index.js`.
  - **macOS:** Full native FlutterFire + network client entitlements (`com.apple.security.network.client` verified in `macos/Runner/*.entitlements`).
  - **Linux:** Pure-Dart REST/Firedart gateway for Auth + Firestore + HTTPS Callable REST wrapper for Cloud Functions, ensuring 100% parity with the same `scholarbird-6b7f3` backend.

---

## 4. Eight-Phase Execution Roadmap

### Phase 1: Existing Project Analysis & Working-Tree Stabilization *(Current Phase — Inspection & Docs Complete)*
- Inspect entire codebase, git history, Firebase rules/functions, Supabase buckets, and Python scraper (`HEAD`).
- **Immediate Post-Approval Hygiene:**
  - Restore accidentally deleted `backend/` Python scraper directory from `HEAD` (`git checkout HEAD -- backend/`).
  - Fix critical bugs identified during reconnaissance (`pro_six_months` plan ID mismatch in `functions/index.js`, `aiHub` nested Firestore rules, UTF-8 mojibake strings, self-assignable moderator signup vulnerability, and `.env` / Admin SDK JSON security cleanup).

### Phase 2: Architecture & Cross-Platform Compatibility Assessment
- Run `flutterfire configure` for `scholarbird-6b7f3` across Android, iOS, Web, macOS, and Windows.
- Design and prototype `FunctionsCallableClient` (using `cloud_functions` where natively supported and authenticated HTTPS `onCall` protocol on Windows/Linux).
- Evaluate and Spike Linux Auth/Firestore adapter (`firedart` vs REST gateway) against `scholarbird-6b7f3`.
- Unify theme tokens (`ScholarBirdColors` + `AppColors`) without changing visual appearance.

### Phase 3: Shared Core & Modular Application Architecture
- Add `lib/core/` responsive layout primitives (`Breakpoints`, `AdaptiveStudentShell`, global desktop/web `ScrollBehavior`).
- Upgrade routing to support URL paths, browser history, auth/role redirects, and deep links while preserving all existing named route entry points.
- Proxy Gemini API calls through a secure Firebase Cloud Function so no API keys ship in client builds.
- Complete the unified Firestore-backed **Community System** (connecting student `CommunityScreen` to Firestore, adding student post submission + moderator approval/rejection queue, and Pro-gating per product decision).

### Phase 4: Mobile Application Compatibility & Polish (Android & iOS)
- Update Android `applicationId` & release signing configuration; fix `Logo_ScholarBird.png` case-sensitivity in `pubspec.yaml`.
- Verify iOS `Info.plist` camera/photo library permission strings and `GoogleService-Info.plist` setup.
- Enforce `PremiumGuard` consistently across premium AI Hub actions and verify end-to-end mobile flows.

### Phase 5: Web Application Development
- Implement wide-screen responsive layouts for Student screens (`HomeContent`, `ScholarshipsScreen` multi-column grid + persistent filter panel, `ScholarshipDetailsScreen` 2-column desktop view, `ProfileScreen`, `AIAdvisorScreen`).
- Migrate `pdf_download_web.dart` from `dart:html` to `package:web`.
- Configure `firebase.json` Hosting (SPA rewrites, cache headers) and verify Chrome/Edge/Firefox/Safari responsiveness.

### Phase 6: Windows, Linux & macOS Desktop Software Development
- Wire `FunctionsCallableClient` for Windows & Linux and the Linux Auth/Firestore adapter.
- Add desktop file-save dialogs for PDFs, camera-availability guards on `image_picker`, window sizing/title setup in `windows/runner/`, `linux/runner/`, and `macos/Runner/`.
- Build and smoke-test native executables (`flutter build windows`, `flutter build linux`, `flutter build macos`).

### Phase 7: Shared Authentication, Database Sync & Cross-Platform Integration Testing
- Verify real-time cross-device synchronization (sign in as the same Student/Moderator/Admin on Mobile, Web, and Desktop simultaneously; test bookmark sync, document upload, application submission, moderator review, and admin approval).
- Add unit, widget, and Firestore rules/functions integration tests covering all roles and platforms.

### Phase 8: Performance Optimization, Security Hardening, Deployment & Final Documentation
- Audit `firestore.rules`, Supabase Storage RLS policies (replacing anon unrestricted writes with signed upload URLs or Firebase-JWT-verified policies), and Cloud Functions rate limits.
- Set up scheduled execution for the Python `backend/` DAAD/Chevening scraper pipeline.
- Package release artifacts (Android AAB/APK, iOS IPA, Firebase Web Hosting deploy, Windows MSIX/installer, Linux bundle/AppImage) and finalize operational documentation.
