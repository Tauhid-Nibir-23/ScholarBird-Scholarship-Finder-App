# ScholarBird — Known Issues, Technical Limitations & Migration Risks

> **Document Classification Note:** Every bug, security issue, schema mismatch, and platform limitation listed below is a **Verified Fact** pinpointed to exact file paths and line numbers during reconnaissance. No fixes have been applied yet per instructions.

---

## 1. Critical & High-Severity Issues

### KI-01: Python Scraper Engine (`backend/`) Unstaged Deletion in Working Tree
- **Location:** `git status` (`backend/*` — 71 files deleted in working tree, intact in `HEAD` commit `acb6059`).
- **Impact:** Running `git commit -a` or `git add .` right now would delete the working DAAD (`DaadScraper`), Chevening (`CheveningScraper`), parser, deduplicator, and orchestrator pipeline from the branch.
- **Recommended Fix:** Run `git checkout HEAD -- backend/` before committing any changes.

### KI-02: Subscription 6-Month Plan (`pro_six_months`) Rejected by Cloud Function
- **Location:**
  - Client: `lib/models/subscription_model.dart` lines 103–111 (`SubscriptionPlan.sixMonths.id == 'pro_six_months'`)
  - Test: `test/premium_upgrade_screen_test.dart` line 18 (tests client enum only, mocks/skips live CF)
  - Server: `functions/index.js` lines 1131–1135 (`PREMIUM_PLANS` defines `pro_monthly`, `pro_yearly`, `pro_lifetime` — **`pro_six_months` is missing!**)
- **Impact:** Any user selecting the **6 Months (৳1299)** card on `PremiumUpgradeScreen` and tapping **Activate PRO** receives `PaymentException: Unknown plan id 'pro_six_months'`.
- **Recommended Fix:** Add `pro_six_months: { durationDays: 180, label: 'Pro 6 Months' }` to `PREMIUM_PLANS` in `functions/index.js` and redeploy functions.

### KI-03: Public Self-Registration as Active Moderator (Privilege Escalation Risk)
- **Location:** `lib/screens/auth/signup_screen.dart` lines 13–18 & 358–366; `firestore.rules` lines 45–47 & 167–168 (`isSelfAssignableRole(role)` returns `role == 'user' || role == 'moderator'`).
- **Impact:** Anyone on the internet can sign up as a `Moderator`, verify their email, and immediately gain read access to all user profiles (`users/{uid}`), uploaded user documents (`Passport`, `Transcript`, `National ID`), applications, support tickets, and contact messages, plus create/edit access on `scholarships` and `community_posts`.
- **Recommended Fix:** Restrict `isSelfAssignableRole` in `firestore.rules` to `role == 'user'` only (or store `moderatorRequestStatus: 'pending'` while keeping `role: 'user'` until an Admin promotes them via `ModeratorManagementPage` / `setUserRole`).

### KI-04: Secrets Bundled in Client Assets (`.env`) & Service Account JSON in `android/app/`
- **Location:**
  - `pubspec.yaml` line 50 (`assets: - .env`) containing `GOOGLE_API_KEY` and `SSLCOMMERZ_*` keys.
  - `lib/services/supabase_config.dart` lines 59–61 (hardcoded Supabase URL + anon JWT fallback; combined with public buckets allowing anon `INSERT`/`UPDATE`/`DELETE`).
  - `android/app/scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json` (Firebase Admin SDK private key file sitting inside `android/app/` — gitignored, not tracked in git, but unsafe on disk inside the mobile build folder).
- **Impact:** On Flutter Web, `/assets/.env` is publicly downloadable by anyone; on Android/iOS/Desktop, APK/EXE/IPA inspection exposes `GOOGLE_API_KEY` and `SSLCOMMERZ_STORE_PASSWORD`.
- **Recommended Fix:** Move `scholarbird-6b7f3-firebase-adminsdk-*.json` outside the Flutter repo (and rotate key if ever shared), remove `.env` from `pubspec.yaml` `assets:`, delete server-only `SSLCOMMERZ_*` secrets from client `.env`, and proxy Gemini requests through Firebase Cloud Functions.

### KI-05: Firestore Rules Block AI Hub History Path (`users/{uid}/aiHub/...`)
- **Location:**
  - `lib/ai_hub/sop/ai_history_service.dart` lines 21–31: writes to `users/{uid}/aiHub/sops/items/{draftId}` and `users/{uid}/aiHub/profileAnalyses/items/{analysisId}` (3 path segments under `users/{uid}`).
  - `firestore.rules` lines 219–223: `match /{subcollection}/{documentId}` only matches **1 collection + 1 document** level under `users/{uid}`, not nested subcollections (`items/{draftId}`).
- **Impact:** `AiHistoryService.saveSopDraft`, `streamSopDrafts`, `saveProfileAnalysis`, and `streamProfileAnalyses` fail silently with `permission-denied` for non-admin students (caught and logged via `debugPrint`, so users lose SOP/analysis history across sessions).
- **Recommended Fix:** Add explicit rule block under `match /users/{userId}`:
  ```javascript
  match /aiHub/{hubDoc}/items/{itemId} {
    allow read, write: if ownsUser(userId) || isAdmin();
  }
  ```

---

## 2. Medium-Severity Functional & Data Consistency Issues

### KI-06: Disconnected Student Community UI vs Moderator Firestore Community
- **Location:** `lib/screens/community/community_screen.dart`, `community_detail_screen.dart`, `community_models.dart` vs `lib/moderator/services/community_service.dart` and `lib/screens/home/home_community_feed.dart`.
- **Impact:** Student Community tab renders 22 hardcoded country groups with in-memory join/post state that resets on navigation and never syncs with Firestore `community_channels` / `community_posts`. Moderator post-approval workflow and Pro-subscription community gating from the product spec are not implemented.

### KI-07: Premium Gate (`PremiumGuard`) Imported But Bypassed on AI Hub Screens
- **Location:** `lib/screens/ai_advisor/ai_advisor_screen.dart`, `lib/ai_hub/sop/sop_generator_screen.dart` (line 26), `lib/ai_hub/profile_analysis/profile_analysis_screen.dart` (line 27), `lib/screens/ai_advisor/chat_screen.dart` (line 27).
- **Impact:** Although `PremiumFeature` defines `aiRecommendations`, `sopGenerator`, and `aiChatAssistant`, and those screens import `PremiumGuard`, none of them wrap their generation buttons or bodies in `PremiumGuard` — allowing free-tier users unrestricted Gemini usage.

### KI-08: Application Status & Timestamp Field Naming Drift
- **Location:**
  - `ApplicationService.submit` & `startScholarshipTracking` write `status: 'IN_PROGRESS'`, `appliedDate`, `lastUpdated`.
  - `AdminDashboard` (`lib/admin/dashboard_page.dart` lines 142–146 & 422) counts `status == 'approved'` and sorts by `appliedAt`, while `verifyApplication` (`functions/index.js` line 400) writes `'accepted'` or `'awarded'` (never `'approved'`) and `updatedAt`!
- **Impact:** `"Approved applications"` stat card on the Admin Dashboard always shows `0` for applications accepted via `ApplicationPage` / `verifyApplication`, and `"Recent applications"` displays `"Date not available"` when `appliedDate` is present instead of `appliedAt`.

### KI-09: Corrupted UTF-8 Characters (Mojibake) in UI & Rules Comments
- **Location:**
  - `lib/admin/application_page.dart` lines 457, 546, 631, 699, 774 (visible search hint and `—` fallback badges render as `ÃƒÆ’Ã†â€™...`!).
  - `lib/screens/applications/application_details.dart` line 98 (`'Checklist ? $completed / ...'` where bullet/dash became `?`).
  - `lib/admin/admin_dashboard.dart` lines 235, 255; `lib/screens/mentor/mentor_hub_screen.dart` line 1; `firestore.rules` comments.
- **Impact:** Directly degrades visual professionalism in the Admin Applications table and dialogs.

### KI-10: AI Recommendations Full-Catalog Prompt Scaling Bottleneck & Model Name Verification
- **Location:** `lib/screens/ai_advisor/ai_advisor_screen.dart` lines 35–40; `lib/ai_hub/services/gemini_service.dart` lines 82–85 & 229–230.
- **Impact:**
  1. `AIAdvisorScreen` downloads the entire `scholarships` collection client-side and embeds every record as JSON inside one Gemini prompt. Once hundreds/thousands of scraped scholarships are ingested, this will increase Firestore read bills, latency, and prompt token usage. Pre-filtering top ~30 candidates locally (or via the Python/Cloud Function recommendation engine) before prompting Gemini will keep latency low.
  2. `GeminiService` hardcodes `'gemini-3.5-flash'` and `'gemini-3.5-flash-lite'`; verify against the active Google AI Studio model IDs supported by `google_generative_ai: ^0.4.7` (or make configurable via env/Remote Config).

---

## 3. Cross-Platform & Build Migration Risks

| Risk ID | Platform(s) | Technical Risk | Mitigation Strategy |
|---|---|---|---|
| **MR-01** | Android, iOS, macOS, Windows | `lib/firebase_options.dart` only defines Web `FirebaseOptions` (`1:792116114321:web:...`) for all platforms. | Run `flutterfire configure --project=scholarbird-6b7f3` to generate per-platform options (`TargetPlatform` switch + `kIsWeb`). |
| **MR-02** | Windows, Linux | `cloud_functions` has **no native Windows or Linux plugin** (`windows/flutter/generated_plugins.cmake` omits `cloud_functions`). | Implement a shared `FunctionsClient` that uses `FirebaseFunctions` on Android/iOS/Web/macOS and standard Firebase HTTPS Callable REST (`POST` with Bearer ID token) on Windows/Linux. |
| **MR-03** | Linux | Official `firebase_core`, `firebase_auth`, `cloud_firestore` plugins do not support Linux desktop natively. | Abstract Auth & Firestore calls behind repository interfaces backed by FlutterFire on Mobile/Web/Windows/macOS and `firedart` / Firebase REST on Linux. |
| **MR-04** | Web | Imperative `Navigator.push(MaterialPageRoute(...))` loses sub-screen state on browser refresh and lacks shareable URLs; `pdf_download_web.dart` uses deprecated `dart:html`. | Introduce declarative URL routing (`go_router` or `onGenerateRoute`) and replace `dart:html` with `package:web`. |
| **MR-05** | Web, Desktop | Student `HomeScreen` uses a mobile-only `BottomNavigationBar` + full-width single-column lists on wide viewports; `ImagePicker.pickImage(source: ImageSource.camera)` throws on desktops without camera delegates. | Add `AdaptiveStudentShell` (`>= 900px` rail/sidebar + multi-column grids) and hide/fallback camera option on desktop/web when unsupported. |
| **MR-06** | Linux, macOS, CI | `pubspec.yaml` `flutter_launcher_icons` specifies `assets/images/Logo_scholarbird.png` (lowercase `s`), while the file on disk is `assets/images/Logo_ScholarBird.png` (uppercase `S`); Android `applicationId` is still `com.example.scholarbird`. | Align asset filename casing and set production `applicationId` / bundle identifiers before store/desktop packaging. |
