# ScholarBird — Development Log & Architectural Decisions

> **Document Classification Note:** Chronological and technical record of findings, verified historical decisions, and pending decisions requiring project-owner confirmation before code changes begin.

---

## Entry 001 — Initial Master Project Reconnaissance (2026-11-24)

### Scope of Inspection
- Full directory tree across `lib/` (167 Dart files), `test/` (11 test files), `functions/` (Cloud Functions v2), `firestore.rules`, `firestore.indexes.json`, `assets/`, and platform runners (`android/`, `ios/`, `web/`, `windows/`, `linux/`, `macos/`).
- Git commit history (`git log`) and unstaged working-tree diff (`git status`, `git diff`, `git show HEAD:...`).
- Non-destructive verification via `flutter analyze` and `flutter test`.

### Key Verified Findings
1. **Test & Static Analysis Baseline:**
   - Environment: Flutter `3.44.2` (stable), Dart `3.12.2` on Windows.
   - `flutter test`: **91/91 tests passing** across 11 test suites (`widget_test`, `premium_upgrade_screen_test`, moderator shell/profile/composer/report/classification/action-runner tests, admin rules/moderator-service tests, and `reference_resource_model_test`).
   - `flutter analyze`: **0 errors, 0 warnings**, 1,517 stylistic `info` lints.
2. **Three-Tier Role Architecture Already Operational:**
   - Beyond the original Student (`user`) and Admin (`admin`) roles, a full **Moderator (`moderator`)** tier has been built (`lib/moderator/`, `functions/index.js`, `firestore.rules`) with its own responsive shell (`kModeratorBreakpoint = 900`) and immutable audit logging (`activity_logs`).
3. **Hybrid Firebase + Supabase Storage Architecture:**
   - Cloud Firestore (`scholarbird-6b7f3`) is the sole database for structured application, user, scholarship, resource, journey, moderation, and mentor data.
   - Supabase Storage (`unhqqupfesjhjzjioweg.supabase.co`) is used for all binary object storage across 8 buckets (`documents`, `profile-images`, `mentor-images`, `scholarship-banners`, `notification-images`, `admin-images`, `reference-resources`, `journey-covers`).
   - Recent commit `acb6059` consolidated `reference_resources` metadata from Supabase Postgres back into Cloud Firestore so admin authorization relies on `firestore.rules` rather than Supabase anon RLS.
4. **Critical Working-Tree Discovery — Python Scraper Engine (`backend/`):**
   - Commit `acb6059` (`HEAD`) contains the full 71-file Python scraper backend (`DaadScraper`, `CheveningScraper`, `ScraperOrchestrator`, `parser/`, `firebase/upload.py`, `recommendation/`).
   - In the local working directory, `backend/` is currently marked as unstaged deleted (`D`), while unstaged edits in `functions/index.js` and `lib/services/subscription_*.dart` introduce `grantPremiumDemo`.
   - **Action Deferred Pending Approval:** Do **not** stage deletions of `backend/`; restore `backend/` from `HEAD` before making the next commit.

---

## Verified Existing Technical Decisions (Preserved)

| Decision ID | Decision | Status | Rationale Found in Repo |
|---|---|---|---|
| **TD-01** | Use **Cloud Firestore** as canonical database (not Realtime DB) | Active | Used across all 17+ collections and subcollections with `firestore.rules`. |
| **TD-02** | Canonical role stored at `users/{uid}.role` (`'user'`, `'moderator'`, `'admin'`) with boolean mirrors `isAdmin` / `isModerator` | Active | Enforced in `firestore.rules` (`roleOf(uid)`), `UserRole`, `RoleNavigation`, and `setUserRole` Cloud Function. |
| **TD-03** | Dual-write scholarship applications to `/applications/{id}` and `/users/{uid}/applications/{id}` | Active | Avoids Firestore `collectionGroup` rule evaluation bottlenecks while keeping per-user student queries fast; `adminListApplications` backfills legacy single-path records. |
| **TD-04** | Route privileged moderation, verification, role, and Pro-grant writes through **Cloud Functions v2 (`onCall`)** | Active | Guarantees server-side role checks and atomic writes to `activity_logs` (where client writes are blocked by `allow write: if false`). |
| **TD-05** | Keep **Reference Point** (`reference_points` — unpaid faculty/professor directory) separate from **Mentor Hub** (`mentors_marketplace` — paid mentor sessions) | Active | Documented in `lib/services/firestore_collections.dart` to prevent domain collision. |
| **TD-06** | Store binary uploads in **Supabase Storage** (`withData: true` bytes) and metadata/URLs in **Cloud Firestore** | Active | Works uniformly across mobile and web without requiring Firebase Storage Blaze bucket setup. |

---

## Open Decisions Requiring User Approval Before Coding

1. **OD-01 — Restoring `backend/` in Working Tree:**
   - Confirm restoring the 71unstaged-deleted Python scraper files (`git checkout HEAD -- backend/`) while keeping the `grantPremiumDemo` subscription refactor (after fixing the `pro_six_months` bug).
2. **OD-02 — Moderator Signup Security Policy:**
   - Currently `SignUpScreen` and `firestore.rules` allow any anonymous visitor to self-register as a `moderator`. Should public signup be restricted strictly to `'user'` (Student) — or create a `'moderator_applicant'` pending state — so only Admins can grant active `'moderator'` privileges via `ModeratorManagementPage`?
3. **OD-03 — Community System Consolidation & Pro Gate:**
   - Should we replace the static/in-memory student `CommunityScreen` with the live Firestore `community_channels` + `community_posts` backend, add student post creation -> moderator approval/rejection queue (`status: 'pending' | 'approved' | 'rejected'`), and gate student Community access (or posting) behind ScholarBird Pro?
4. **OD-04 — Linux Desktop Strategy:**
   - Because official FlutterFire lacks native Linux plugins, confirm using a clean gateway interface backed by pure-Dart Firebase REST/`firedart` + HTTPS `onCall` REST adapter on Linux (and HTTPS `onCall` REST adapter for Cloud Functions on Windows) so all platforms share `scholarbird-6b7f3`.
5. **OD-05 — Gemini API Key Security:**
   - Confirm moving Gemini calls behind a Firebase Cloud Function (using Firebase Secrets for `GEMINI_API_KEY`) and removing `.env` from `pubspec.yaml` `assets:` before Web/Desktop deployment.
