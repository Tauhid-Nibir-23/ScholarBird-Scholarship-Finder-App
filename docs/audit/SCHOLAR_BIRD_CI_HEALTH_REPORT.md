# ScholarBird CI/CD & Test Health Report

> Audit Date: 2026-12-10  
> Workflows Inspected: `.github/workflows/ci.yml` (134 lines), `.github/workflows/release.yml` (174 lines)

---

## 1. Workflow-by-Workflow Status & Local Reproduction Results

### A. `.github/workflows/ci.yml` — `ScholarBird Three-Platform CI`

| Job | Reported CI Status | Local Verification Result | Exact Root Cause / Notes |
|---|---|---|---|
| `secret-scan` | Passed | Exits `0` **WITH critical history warning** | Runs `python scripts/secret_scan.py --include-history --fail-on-worktree`. Worktree & build bundles are clean (0 findings). **However**, prints `[CRITICAL][git_history][ADMIN_SDK_JSON] 69831a3b85e3:scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json`, exiting `0` only because `--fail-on-history` is omitted! |
| `flutter-quality` | **Failed** *(at formatting step; analyzer & tests skipped)* | **Reproduced Failure (`exit code 1`)** at `dart format`; Analyzer & Tests pass locally | `dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test` failed: **13 of 122 files unformatted** (listed below). Downstream `flutter analyze --no-fatal-infos packages apps` ran locally and passed (`0` errors, `0` warnings, `570` infos; `655` infos including `test`), and `flutter test --no-pub` passed **`+204` tests** (`0` failures). Note: CI pins Flutter `3.44.2`; local SDK is `3.47.4` (Dart `3.13.3`). |
| `firebase-functions` | Passed | **Passed (`17 / 17`)** | `node --check backend/firebase/functions/index.js` passed; `node --test backend/firebase/functions/security.test.js` passed 17/17 tests in ~326ms. *(Note: CI does not test `firestore.rules.test.js` emulator or `cloudflare/gemini-proxy-worker/security.test.js`!)*. |
| `python-scrapers` | **Failed** | **Reproduced Failure** | CI runs `pip install -r backend/requirements.txt pytest` then `python -m pytest backend/tests -v`. Fails immediately during import/collection because **`backend/requirements.txt` comments out nearly all runtime dependencies (`beautifulsoup4`, `httpx`, `lxml`, `requests`, `python-dotenv`, `firebase-admin`) and omits `rapidfuzz` & `python-dateutil` entirely**, while `backend/parser/__init__.py:28` -> `duplicate.py:43` (`from rapidfuzz import fuzz`) and 20 extractor files (`from bs4 import BeautifulSoup`) import them unconditionally at module load! |
| `build-web` | Skipped *(needs `flutter-quality`)* | Blocked by `flutter-quality` | Runs `flutter build web --release --dart-define-from-file=../../config/env/testing.json`. Unblocked once formatting passes. |
| `build-android` | Skipped *(needs `flutter-quality`)* | Blocked by `flutter-quality` | Notice: if `ANDROID_GOOGLE_SERVICES_JSON_B64` is unset AND `apps/mobile/android/app/google-services.json` is absent, job logs a notice and skips `gradle assembleRelease` cleanly (`apps/mobile/android/app/google-services.json` is currently present in worktree). |
| `build-windows` | Skipped *(needs `flutter-quality`)* | Blocked by `flutter-quality` | Runs on `windows-latest` (`flutter build windows --release --dart-define-from-file=../../config/env/testing.json`). Cannot be compiled locally on Linux (`x86_64`), so relies on GitHub `windows-latest` runner. |

### B. `.github/workflows/release.yml` — `ScholarBird Controlled Production Release`
- Manual `workflow_dispatch` gated by `confirm_production == 'DEPLOY_PRODUCTION'` and `verify-before-release` (includes `cloudflare/gemini-proxy-worker/security.test.js`, which passed **12 / 12** locally).
- **Critical Flaw**: `release-web`, `release-android`, and `release-windows` build with `--dart-define-from-file=../../config/env/production.json` where `"GEMINI_PROXY_URL": ""` and **no `--dart-define=GEMINI_PROXY_URL=...` secret/var is passed** — guaranteeing shipped production binaries fail AI requests (`CloudAiRepository` fail-closed guard)! Also lacks `python-scrapers` verification before release.

---

## 2. Exact List of 13 Unformatted Dart Files Failing `ci.yml`

Verified via `dart format --output=none --set-exit-if-changed apps/mobile/lib apps/web/lib apps/desktop/lib packages test`:
1. `apps/web/lib/presentation/screens/web_home_view.dart`
2. `apps/web/lib/presentation/screens/web_scholarship_camera_web.dart`
3. `apps/web/lib/presentation/screens/web_shell_screen.dart`
4. `packages/data/lib/repositories/firebase_community_mentor_knowledge_repository.dart`
5. `packages/presentation/lib/admin/scholarship_media_capture.dart`
6. `packages/presentation/lib/admin/web_admin_components.dart`
7. `packages/presentation/lib/admin/web_applications_manager.dart`
8. `packages/presentation/lib/admin/web_scholarship_manager.dart`
9. `packages/presentation/lib/admin/web_users_manager.dart`
10. `packages/presentation/lib/mentor/mentor_views.dart`
11. `packages/presentation/lib/moderator/moderator_workspace_view.dart`
12. `packages/presentation/lib/moderator/web_moderator_panel.dart`
13. `test/qa/web_feature_parity_test.dart`

---

## 3. Additional Python & CI Test Defects Uncovered

1. **`backend/tests/` Silent False-Pass Bug Under `pytest`**:
   - `test_duplicate.py`, `test_firestore.py`, `test_normalization.py`, and `test_chevening.py` implement custom `_PASS`/`_FAIL` counter helpers (`expect`, `check`, `_expect_equal`) **without calling `assert`**. When `pytest` imports and runs `test_*` functions directly (skipping `main()`), assertion failures only increment `_FAIL` and print `FAIL`, returning exit code `0` to `pytest`!
2. **Live Network Dependency in `test_chevening.py:496-539`**:
   - `TestCheveningLive.test_two_records_produced_live` attempts live HTTP fetches to `chevening.org` during `pytest backend/tests` (fails on offline/sandboxed environments or upstream site changes/rate-limiting).
3. **UTF-8 BOM Characters**:
   - `backend/tests/test_chevening.py` and `backend/tools/import_manual_scholarships.py` begin with `U+FEFF` UTF-8 BOM.
4. **Missing CI Coverage**:
   - `ci.yml` does **not** run `node --test backend/cloudflare/gemini-proxy-worker/security.test.js` (only `release.yml` runs it).
   - `ci.yml` does **not** run `backend/firebase/firestore.rules.test.js` against the Firestore Emulator (`@firebase/rules-unit-testing`).
   - **12 of 24** Dart test files still test legacy `lib/` (`package:ScholarBird/...`) rather than active `packages/*` & `apps/*`; **0 runtime tests** exist for Linux REST writes, Mobile/Desktop Edit Profile/Documents/Notifications, SOP/Profile Analysis persistence & PDF export, or mixed-currency revenue analytics.
   - `flutter analyze lib` (legacy tree, not run in CI) reports **1,479 `info`** issues (0 errors/warnings).

---

## 4. Recommended Fixes for CI Health

1. Format the 13 failing Dart files with `dart format` (prefer matching CI's pinned Flutter version or updating `.github/workflows/*.yml` consistently).
2. Fix `backend/requirements.txt` to explicitly declare and uncomment runtime + CI test dependencies (`rapidfuzz`, `beautifulsoup4`, `httpx`, `python-dateutil`, `python-dotenv`, `lxml`, `firebase-admin`, `APScheduler`, `pytest`).
3. Convert `expect`/`check`/`_expect_*` helpers in `backend/tests/` to real `assert`s (or `assert ok, detail`), and guard `TestCheveningLive` behind a `@pytest.mark.live` marker skipped in offline unit CI.
4. Add `node --test backend/cloudflare/gemini-proxy-worker/security.test.js` and Firestore Emulator rules testing (`firestore.rules.test.js`) into `.github/workflows/ci.yml`.
5. Clean the historical credential commit from Git history (after verifying GCP key revocation) and upgrade `ci.yml` secret scan to include `--fail-on-history`.
6. Pass `--dart-define=GEMINI_PROXY_URL=...` (Cloudflare Worker URL) in `release.yml` production build steps.
