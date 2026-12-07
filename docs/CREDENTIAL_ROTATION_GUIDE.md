# ScholarBird — Google Cloud & Firebase Credential Rotation Guide

**Project:** `scholarbird-6b7f3`  
**Scope:** Safe manual IAM key rotation and migration toward Application Default Credentials (ADC) / Workload Identity Federation.

> **Safety Notice:** Do **not** delete an active production service-account key until its replacement (`ADC`, Workload Identity, or newly generated key) is configured and verified end-to-end—unless active unauthorized compromise is suspected.

---

## 1. Exposed & Identified Service Account Key Inventory

| Key Identifier (Prefix) | Artifact Filename | Classification | Exposure / Location Found | Required Action |
| --- | --- | --- | --- | --- |
| `0a5297df90` | `scholarbird-6b7f3-firebase-adminsdk-fbsvc-0a5297df90.json` | Firebase Admin SDK Private Key | Added in local Git commit `69831a3b85e3967d627d06ac6adfa345b36c2481` (`backup-before-secret-cleanup`, `2026-08-08`). Not on `HEAD` (`feat/three-platform-migration`), `main`, or `origin/main`. | **Mandatory Revocation** in GCP IAM + drop/purge `backup-before-secret-cleanup` (see `docs/GIT_HISTORY_CLEANUP_GUIDE.md`). |
| `e920279645` | `scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json` | Firebase Admin SDK Private Key (Local Active) | Untracked file previously located at `android/app/scholarbird-6b7f3-firebase-adminsdk-fbsvc-e920279645.json` and referenced by local `.env` `FIREBASE_CREDENTIALS_PATH`. **Relocated** outside the repository to `%USERPROFILE%\.scholarbird\credentials\`. | **Recommended Rotation** in GCP IAM once ADC or replacement key is validated, especially if the workspace was ever backed up/synced externally. |
| `android/app/google-services.json` | Firebase Android Client Config (non-private identifier + Android API key) | Client Config | Tracked in commit `7c968613ee49e73f6d0ca82117ca8e3ac1a90b57` (`main`, `origin/main`, `feat/three-platform-migration`). Note: `apps/mobile/android/app/google-services.json` is gitignored. | Apply Google Cloud Console **API key application & API restrictions** (restrict Android keys by package name + SHA-1 fingerprint; Web keys by HTTP referrer). Optionally untrack legacy `android/app/google-services.json` when retiring root `android/`. |

---

## 2. Step-by-Step Service Account Key Rotation (`scholarbird-6b7f3`)

### Step A — Inspect Existing Service Account Keys in GCP IAM
Identify the exact service account owning keys `0a5297df90` and `e920279645` (typically `firebase-adminsdk-xxxxx@scholarbird-6b7f3.iam.gserviceaccount.com`):
```bash
gcloud config set project scholarbird-6b7f3
gcloud iam service-accounts list --project scholarbird-6b7f3
gcloud iam service-accounts keys list \
  --iam-account=SERVICE_ACCOUNT_EMAIL \
  --project scholarbird-6b7f3
```

### Step B — Prefer Keyless Application Default Credentials (ADC)
`backend/firebase/firebase_config.py` now supports ADC & Workload Identity automatically without needing long-lived JSON private keys on disk:

1. **Local Developer Workstation (Keyless ADC):**
   ```bash
   gcloud auth application-default login
   ```
   Then set in local `.env` (gitignored):
   ```ini
   FIREBASE_CREDENTIALS_PATH=
   FIREBASE_USE_ADC=true
   ```
2. **GitHub Actions / Automated Runners (Workload Identity Federation):**
   Configure GCP Workload Identity Provider + `google-github-actions/auth@v2` and omit static JSON key files entirely (`GOOGLE_APPLICATION_CREDENTIALS` is provisioned ephemerally).
3. **If a Downloadable Key Must Be Used Temporarily (Fallback Only):**
   Create the new key in GCP Console / CLI, save it strictly **outside** the repository (`~/.scholarbird/credentials/`), update `.env`, verify scraper runs succeed, and then proceed to Step C.

### Step C — Validate Python Uploader Using New Auth Before Deleting Active Key
```powershell
python -c "import backend.firebase.firebase_config as fc; app = fc.get_firebase_app(); print('Firebase Admin OK:', app.name)"
```

### Step D — Revoke Exposed Keys in Google Cloud IAM
Revoke `0a5297df90` (exposed in commit `69831a3b`) immediately, and revoke `e920279645` once ADC or replacement key validation in Step C passes:
```bash
# Find full 40-char KEY_ID matching prefix 0a5297df90 and e920279645 from Step A output:
gcloud iam service-accounts keys delete FULL_KEY_ID_0a5297df90 \
  --iam-account=SERVICE_ACCOUNT_EMAIL \
  --project scholarbird-6b7f3

# After replacement / ADC is verified:
gcloud iam service-accounts keys delete FULL_KEY_ID_e920279645 \
  --iam-account=SERVICE_ACCOUNT_EMAIL \
  --project scholarbird-6b7f3
```

---

## 3. Rotate Non-IAM Production Secrets Checklist
If `.env` or developer backups may have exposed additional non-public secrets prior to cleanup:
1. **Gemini Server Secret:** Rotate in Google AI Studio / GCP and run `firebase functions:secrets:set GEMINI_API_KEY`.
2. **SSLCommerz Merchant Credentials:** Rotate store password if needed and update `firebase functions:secrets:set SSLCOMMERZ_STORE_PASSWORD`.
3. **Firebase Admin Audit Logs:** Enable Data Access / Admin Activity logs in GCP Cloud Logging to inspect historical usage of key `0a5297df90`.
