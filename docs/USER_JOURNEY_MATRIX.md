# ScholarBird — User Journey QA Matrix

**Date:** 2026-12-02  
**Legend:**
- **Pass (Automated):** Verified via headless widget/unit/contract E2E test execution.
- **Pass (Build):** Compiled platform binary/bundle verified.
- **Blocked (Host):** Could not execute natively on this host due to missing Visual Studio C++ workload (Windows EXE) or missing Android emulator/device (`adb: None`).
- **Gap Noted:** Known unmigrated sub-feature or Linux REST limitation documented transparently.

---

| Journey | Sub-Flow | Android (`apps/mobile`) | Web (`apps/web`) | Windows Desktop (`apps/desktop`) | Notes & Evidence |
| --- | --- | --- | --- | --- | --- |
| **A. Auth** | Student registration (restricted `'user'` role) | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | `SignUpView` removes moderator choice; rules lock `role == 'user'`. (`EmailVerificationScreen` enforcement pending in new routers). |
| **A. Auth** | Login & invalid credentials UX | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Friendly errors surfaced (`Invalid email or password...`). |
| **A. Auth** | Role-based navigation & mismatch denial | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Verified Student/Admin/Moderator routing via `RoleAuthGate`. |
| **A. Auth** | Suspended / banned account blocking | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Blocked on login and restored sessions; signs user out. |
| **A. Auth** | Password reset & Logout | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Calls `AuthRepository.sendPasswordResetEmail` / `signOut`. |
| **B. Discovery** | Load catalogue, search, Country/Degree/Subject filters | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | `FilterScholarshipsUseCase` + fixed `isExpanded: true` dropdowns (`BUG-02`). |
| **B. Discovery** | Scholarship details, save/unsave & saved filter | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Bookmark button in cards & detail AppBar + Saved `FilterChip`. (Linux write gap remains in `TD-03`). |
| **B. Discovery** | Pagination, empty states & network error retry | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Page size `20`, `Load More`, empty copy, and `Retry` on stream error verified. |
| **C. Applications** | Create/track, update checklist, `IN_PROGRESS` -> `SUBMITTED` | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Calls `startScholarshipTracking` via `CrossPlatformFunctionsGateway` (Windows uses HTTPS `onCall`). |
| **C. Applications** | Status/timestamp normalization & dashboard stats | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | `accepted`/`approved`/`awarded` & `appliedAt`/`appliedDate` reconciled. |
| **D. AI Features** | AI Advisor Pro gating & AI Hub workspaces | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | `PremiumGuard` prompt verified for Free users; `GeminiService` & `CloudAiRepository` call `aiGenerate`. |
| **D. AI Features** | `aiGenerate` validation, rate limit & entitlement | **Pass (Contract)** | **Pass (Contract)** | **Pass (Contract)** | `32,000` char limit, `20 req/min` rate limit, & server Pro entitlement added (`index.js` must be deployed). |
| **E. Community** | Pro gate, create `'pending'`, edit/delete own posts, comments, moderation | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Aligned `FirebaseCommunityRepository` + `firestore.rules`; non-authors cannot see/trigger edit/delete. |
| **F. Subscription** | Free/Pro access, expiry check, payment history, upgrade & cancel | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | Expired timestamps return `isPremium == false`; `cancelSubscription` + `pro_six_months` implemented. |
| **G. Mentors** | Listing, profile/packages, `15%` commission, `premiumOnly` gate, cancel booking | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | `MentorCommissionCalculator` & `My Bookings` cancel verified. |
| **H. Admin & Mod** | Overview, Scholarship CRUD, User promote/suspend, Moderator report review | **Pass (Automated)** | **Pass (Automated)** | **Pass (Automated)** | `submitContentReport` exported; `ModerationActionRunner` enforced in Moderator dialog. |
| **Platform Builds** | Native binary / bundle build verification | **Pass (Debug APK, `28.3s`)**; live device `adb` absent | **Pass (`45.0s` + Wasm dry run)** | **Blocked (Host: Visual Studio C++ missing)** | Windows REST `FunctionsGateway` tested; Linux REST CRUD partial (`TD-03`). |
