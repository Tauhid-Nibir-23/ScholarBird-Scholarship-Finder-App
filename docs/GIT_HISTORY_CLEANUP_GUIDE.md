# ScholarBird — Safe Git History Cleanup Guide (`git-filter-repo`)

**Scope:** Safely purging commit `69831a3b85e3967d627d06ac6adfa345b36c2481` (`scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json`) from repository history.  
**Precondition Rule:** Do **not** rewrite history or force-push until explicit team approval is granted, backups exist, and key revocation (`CREDENTIAL_ROTATION_GUIDE.md`) is planned/completed.

---

## 1. Recorded Pre-Cleanup Repository State

Captured immediately prior to history cleanup:
- **Current Branch (`HEAD`):** `feat/three-platform-migration`
- **Current Commit:** `acb605963ffedb17d7288a82f53614c39b84d086`
- **Configured Remote:** `origin` -> `https://github.com/Tauhid-Nibir-23/ScholarBird-Scholarship-Finder-App.git`
- **Branches & Reachability:**
  - `backup-before-secret-cleanup` (`69831a3b85e3967d627d06ac6adfa345b36c2481`) — **ONLY branch containing `scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json`**.
  - `main`, `remotes/origin/main`, `feat/three-platform-migration`, `migration-head-backup` — do **not** contain `69831a3b85e3967d627d06ac6adfa345b36c2481`, though all contain `android/app/google-services.json` from commit `7c968613ee49e73f6d0ca82117ca8e3ac1a90b57`.
- **Collaborators Recorded (`git shortlog -sn --all`):** Single contributor (`Tauhid-Nibir-23`, 17 commits).

---

## 2. Step-by-Step Verification & Backup Before Cleanup

1. **Create an Encrypted / Offline Mirror Backup Outside Workspace:**
   ```bash
   cd ..
   git clone --mirror ./ScholarBird-Scholarship-Finder-App-main ./ScholarBird-mirror-backup.git
   ```
2. **Confirm Remote State & Collaborators:**
   Verify on GitHub whether any forks, PR snapshots, CI caches, or team clones hold `backup-before-secret-cleanup` or old commits.

---

## 3. Case A — Delete Local-Only Exposed Branch (Safest, Zero Public History Rewrite)

Because `git branch -a --contains 69831a3b85e3967d627d06ac6adfa345b36c2481` confirmed `69831a3b` exists **only** on local branch `backup-before-secret-cleanup` (not on `main`, `feat/three-platform-migration`, or `origin/main`):

1. Delete the local backup branch holding `69831a3b` (after verifying nothing unique is needed from it — its diff is only `scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json`):
   ```bash
   git branch -D backup-before-secret-cleanup
   ```
2. Expire reflogs & prune unreachable objects locally:
   ```bash
   git reflog expire --expire=now --all
   git gc --prune=now --aggressive
   ```
3. **Effect:** Removes `69831a3b` and blob `0a5297df90` from local `.git` objects **without rewriting `main` or `feat/three-platform-migration` commit hashes** and without requiring any force-push!

---

## 4. Case B — Full History Purge Using `git-filter-repo` (If Remote or Legacy `google-services.json` Purge Is Also Required)

If you also want to guarantee every clone/ref has zero historical trace of `*firebase-adminsdk*` (and optionally legacy `android/app/google-services.json`) across all refs:

1. **Install `git-filter-repo`** (run in an isolated fresh clone, NEVER inside your only working tree):
   ```bash
   pip install git-filter-repo
   ```
2. **Run Path-Based History Strip on a Fresh Mirror Clone:**
   ```bash
   git clone --no-local ./ScholarBird-Scholarship-Finder-App-main ./scholarbird-clean-repo
   cd scholarbird-clean-repo
   git filter-repo --invert-paths \
     --path scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json \
     --path-glob '*firebase-adminsdk*.json'
   ```
   *(If retiring legacy `android/` and purging `android/app/google-services.json` too, add `--path android/app/google-services.json`.)*
   - **Effect:** Rewrites all reachable commits/trees to omit matching paths as if they were never committed; old commit SHAs change on rewritten branches.
3. **Verify Cleaned History Using ScholarBird Secret Scanner:**
   ```bash
   python scripts/secret_scan.py --include-history --fail-on-worktree --fail-on-history
   ```
   Confirm exit code **`0`** (`0` worktree + `0` history findings).
4. **Coordinated Remote Push (Requires Explicit Approval):**
   - Notify any collaborators to re-clone (not merge) the cleaned repository.
   - Force-push rewritten branches only after explicit team sign-off:
     ```bash
     git push --force-with-lease origin <branch-name>
     ```
   - **Limitation Notice:** Rewriting Git history does **not** revoke leaked keys inside GitHub PR caches, third-party mirrors, or forks. Key revocation in GCP IAM (`CREDENTIAL_ROTATION_GUIDE.md`) remains mandatory.
