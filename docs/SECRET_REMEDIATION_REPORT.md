# ScholarBird — Secret Exposure & Remediation Report (`ISSUE-001`)

**Audit & Remediation Date:** 2026-12-02  
**Project:** `scholarbird-6b7f3`  
**Security Policy:** Zero credential values, private keys, or API secrets are recorded in this report—only filenames, key identifiers, commit hashes, and verification statuses.

---

## 1. Investigation Summary

A metadata-only Git history scan (`git log --all`), workspace inventory, `.gitignore` audit, Python/Functions inspection, and Mobile/Web build-bundle inspection established the following facts:

1. **Historical Admin SDK Key in Local Backup Branch (`backup-before-secret-cleanup`):**
   - Commit `69831a3b85e3967d627d06ac6adfa345b36c2481` (`Cleanup Session`, `2026-08-08`) added `scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json` (`ADMIN_SDK_JSON`).
   - Verified via `git branch -a --contains 69831a3b85e3967d627d06ac6adfa345b36c2481`: reachable **only** on local branch `backup-before-secret-cleanup`, **not** present in `main`, `feat/three-platform-migration`, or `remotes/origin/main`.
2. **Untracked Active Admin SDK Key Previously Inside Android Folder:**
   - Untracked local key `android/app/scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json` resided inside legacy `android/app/` and was referenced by local `.env` `FIREBASE_CREDENTIALS_PATH`.
3. **Android Legacy Config Tracked in History:**
   - Commit `7c968613ee49e73f6d0ca82117ca8e3ac1a90b57` (`Again Commit`, `2026-07-23`) added `android/app/google-services.json` (client identifiers + Firebase Android API key; not a private Admin SDK certificate). Modern `apps/mobile/android/app/google-services.json` is gitignored.
4. **Build Bundles & Client Code:**
   - Verified zero `*firebase-adminsdk*`, `*service-account*`, `.env*`, `*.jks`, or private key blocks inside `apps/web/build/web` and `apps/mobile/build/`.

---

## 2. Automated Repository & Code Remediations Completed

1. **Relocated Local Credential Outside Repository:**
   - Moved `android/app/scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json` outside the workspace into `%USERPROFILE%\.scholarbird\credentials\scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json` and updated local `.env` `FIREBASE_CREDENTIALS_PATH` accordingly. Verified external path resolves cleanly (`RESOLVED_OUTSIDE_REPO= True`, `FILE_EXISTS= True`).
2. **Application Default Credentials (ADC) & Repo-Tree Guard ([firebase_config.py](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/firebase_config.py)):**
   - Added `FIREBASE_USE_ADC=true`, `GOOGLE_APPLICATION_CREDENTIALS`, and GCP runtime detection (`K_SERVICE` / `FUNCTION_TARGET`) using `credentials.ApplicationDefault()` so pipelines and local dev can operate without downloadable service-account JSON keys.
   - Added `_warn_if_inside_app_tree()` logging a security warning if a credential path is ever placed under `/android/`, `/apps/`, `/assets/`, `/packages/`, or `/lib/`.
3. **Hardened `.gitignore` ([.gitignore](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/.gitignore)):**
   - Verified exclusion rules for `.env`, `.env.*` (preserving `.env.example`), `*firebase-adminsdk*.json`, `*service-account*.json`, `credentials/`, `backend/credentials/`, `*.jks`, `*.keystore`, `*.p12`, `*.pfx`, `*.pem`, `key.properties`, `.puku/`, and `lib/.puku/`.
4. **Integrated Non-Leaking Secret Scanner ([secret_scan.py](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/scripts/secret_scan.py)) + CI (`secret-scan` in [ci.yml](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/.github/workflows/ci.yml)):**
   - Scans tracked worktree files (`git ls-files`), built Web/Android bundles, and Git commit history (`git log --all`) without ever printing matched secret values.
   - Wired `python scripts/secret_scan.py --include-history --fail-on-worktree` into GitHub Actions `ci.yml` and [verify_workspace.ps1](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/scripts/verify_workspace.ps1).

---

## 3. Verification Results (After Code & Repo Changes)

| Check | Outcome | Observed Result |
| --- | --- | --- |
| `python scripts/secret_scan.py --include-history --fail-on-worktree` | **PASS** (`exit 0`) | `0` worktree findings, `0` build-bundle findings; reports `1` historical local-branch finding (`69831a3b85e3`) until branch purge |
| `python scripts/secret_scan.py --include-history --fail-on-history` | **DETECTED** (`exit 2`) | Confirms scanner blocks CI cleanly if `--fail-on-history` is enabled prior to Git history cleanup |
| External `.env` resolution (`firebase_config._resolve_credentials_path()`) | **PASS** | `RESOLVED_OUTSIDE_REPO= True`, `FILE_EXISTS= True` (zero secrets printed) |
| `python -m pytest backend/tests -q` | **PASS** | **`115 / 115` passed** (`14.32s`, includes new `test_secret_and_firebase_config.py` tests) |
| `flutter test --no-pub` | **PASS** | **`159 / 159` passed** (`0` failures) |
| `flutter analyze --no-fatal-infos --no-pub packages apps test` | **PASS** | **`0` errors, `0` warnings** |
| `node --check` & `node --test backend/firebase/functions/security.test.js` | **PASS** | `11 / 11` passed |

---

## 4. Remaining Manual Operator Actions Required to Close `ISSUE-001`

Until an authorized project owner executes these actions with explicit approval, `ISSUE-001` remains **PARTIALLY REMEDIATED (Action Required)**—do not claim complete historical remediation prematurely:

1. **Revoke `0a5297df90` in Google Cloud IAM** (and rotate `e920279645` after verifying ADC or new external key) per [CREDENTIAL_ROTATION_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/CREDENTIAL_ROTATION_GUIDE.md).
2. **Clean local Git history (`backup-before-secret-cleanup`)** and any remote/fork copies if pushed, following [GIT_HISTORY_CLEANUP_GUIDE.md](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/docs/GIT_HISTORY_CLEANUP_GUIDE.md), then confirm `python scripts/secret_scan.py --include-history --fail-on-history` exits `0`.
3. **Restrict Firebase Client API Keys** in Google Cloud Console Credentials (package + SHA-1 restriction for Android; HTTP referrer allowlist for Web).
