# ScholarBird — Supabase Storage Migration & Cutover Plan

**Target Issue:** `ISSUE-002`  
**Backward Compatibility Guarantee:** Existing user documents are **NOT deleted** during cutover.

---

## 1. Handling Existing Pre-Migration Documents

Prior uploads stored files at `<uid>/<documentType>/<timestamp>-<safeName>` in Supabase `documents` and wrote legacy public URLs into Firestore `users/{uid}/documents/{documentType}.downloadUrl`.

1. **Before Flipping `documents.public = false`:**
   - First deploy the updated Firebase Cloud Functions (`createDocumentUploadUrl`, `finalizeDocumentUpload`, `getDocumentSignedDownloadUrl`, `deleteUserDocument`) with secrets `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY`.
   - `getDocumentSignedDownloadUrl` and `deleteUserDocument` inspect `doc.storagePath` first, and if missing on older records, safely parse `/storage/v1/object/public/documents/<path>` **only** after verifying the extracted path starts with `${ownerUid}/` and contains zero traversal characters (`..`).
2. **Flip Bucket Private (`storage_policies.sql`):**
   - Run [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql) in the Supabase SQL Editor.
   - All prior public URLs in `documents` immediately become unreachable (`400`/`403`/`404`) from unauthenticated browsers, while upgraded clients & Admin screens automatically resolve fresh signed download URLs through `getDocumentSignedDownloadUrl` without re-uploading any existing files!
3. **Optional Post-Cutover Firestore Metadata Cleanup:**
   - Once all active client versions (Mobile, Web, Desktop) are upgraded, run an optional audited one-time backfill script using the Firebase Admin SDK to copy parsed `storagePath` from `downloadUrl` into `storagePath`, set `isPrivateStorage: true`, and remove stale public `downloadUrl` strings from existing `users/*/documents/*` docs.

---

## 2. Step-by-Step Controlled Cutover Sequence

1. **Verify Secrets in Firebase Cloud Functions:**
   ```bash
   firebase functions:secrets:set SUPABASE_URL --project scholarbird-6b7f3
   firebase functions:secrets:set SUPABASE_SERVICE_ROLE_KEY --project scholarbird-6b7f3
   ```
2. **Deploy Cloud Functions & Firestore Indexes/Rules (Requires Explicit Approval):**
   ```bash
   firebase deploy --only functions:createDocumentUploadUrl,functions:finalizeDocumentUpload,functions:getDocumentSignedDownloadUrl,functions:deleteUserDocument --project scholarbird-6b7f3
   ```
3. **Deploy Upgraded Flutter Web / Client Builds:** Ensures Document Vault (`DocumentsService` + `DocumentsSection`) and Admin Viewer (`application_page.dart`) route through `getDocumentSignedDownloadUrl` instead of reading raw public URLs.
4. **Apply [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql) in Supabase Dashboard SQL Editor.**
5. **Post-Cutover Smoke Verification on Live Project:**
   - Confirm old public `/storage/v1/object/public/documents/...` URL fails with access denied when fetched unauthenticated.
   - Upload a test PDF via Student Document Vault, confirm it opens via short-lived signed URL, confirm cross-user download returns `permission-denied`, confirm Admin viewer opens the PDF, and confirm deletion removes both metadata and bucket object.

---

## 3. Rollback Procedure

If an emergency issue occurs with client builds still reading legacy URLs during rollout:
1. **Do NOT remove `storagePath` metadata or Cloud Functions.**
2. Temporary policy rollback (only if emergency unblocking of older un-upgraded app versions is required while clients update):
   - Re-enable temporary read-only `public = true` (`UPDATE storage.buckets SET public = true WHERE id = 'documents';`) **WITHOUT restoring `anon` INSERT/UPDATE/DELETE policies**, so unauthorized anonymous uploads/deletes remain permanently blocked while older clients update.
   - Once client rollout completes, re-apply `UPDATE storage.buckets SET public = false WHERE id = 'documents';` from [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql).
3. If an incident affects signed URLs only (e.g., wrong secret `SUPABASE_SERVICE_ROLE_KEY`), rotate/fix the secret via `firebase functions:secrets:set SUPABASE_SERVICE_ROLE_KEY` and redeploy Cloud Functions — zero SQL or client code rollback needed.
