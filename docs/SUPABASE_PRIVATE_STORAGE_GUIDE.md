# ScholarBird — Supabase Private Storage Architecture Guide (`ISSUE-002`)

**Bucket:** `documents` (`public = false`)  
**Scope:** Private user documents (`passport`, `nationalId`, `cv`, `sop`, `transcript`, `degreeCertificate`, `englishProficiency`, `recommendationLetter`, `other`).

---

## 1. Security Model Overview

Because ScholarBird authenticates users with **Firebase Authentication** (`scholarbird-6b7f3`) rather than native Supabase Auth (`auth.role() == 'anon'` on raw Supabase Flutter calls), RLS policies cannot rely on client-side `anon` JWTs to enforce Firebase UID isolation.

All `documents` operations now flow through **authenticated Firebase Cloud Functions** ([index.js](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/firebase/functions/index.js)):
1. **`createDocumentUploadUrl`**: Authenticates Firebase caller -> verifies non-suspended/non-banned status in `users/{uid}` -> enforces `30 ops/hour` sliding-window rate limit -> validates `documentType`, MIME (`application/pdf`, `image/png`, `image/jpeg`), filename safety (no path traversal), and size (`1 B .. 10 MB`) -> constructs deterministic server path `<uid>/<documentType>/<timestamp>-<nonce>-<safeFileName>` -> mints a `300s` Supabase signed upload URL using server-only `SUPABASE_SERVICE_ROLE_KEY`.
2. **`finalizeDocumentUpload`**: Verifies ownership prefix, confirms object existence via Supabase `/storage/v1/object/info/documents/...`, saves canonical private metadata (`storageBucket`, `storagePath`, `contentType`, `fileSize`, `isPrivateStorage: true`, clears legacy `downloadUrl`), removes superseded private objects for that slot, and logs an activity audit event.
3. **`getDocumentSignedDownloadUrl`**: Authenticates caller -> verifies `ownerUid === callerUid` OR live Firestore `role` is `'admin'` / `'moderator'` -> resolves trusted `storagePath` from `users/{ownerUid}/documents/{documentType}` (or safely parses pre-migration legacy `/public/documents/<uid>/...` URLs) -> mints a **`120s` short-lived signed read URL** -> emits audit log (without logging tokens/URLs).
4. **`deleteUserDocument`**: Authorizes `ownerUid === callerUid` OR live `'admin'` (moderators & peer students denied) -> deletes object from private Supabase storage -> deletes Firestore document record -> emits audit log.

---

## 2. Required Server Secrets & Environment Variables (Names Only)

Never commit or bundle private secrets in `.env`, Flutter assets, or client code. Configure strictly in Firebase Cloud Functions Secret Manager:
- `SUPABASE_URL` — Project base URL (`firebase functions:secrets:set SUPABASE_URL`)
- `SUPABASE_SERVICE_ROLE_KEY` — Service-role secret key (`firebase functions:secrets:set SUPABASE_SERVICE_ROLE_KEY`)

Client builds (`apps/mobile`, `apps/web`, `apps/desktop`) use only the cross-platform `FunctionsGateway` (`createDocumentUploadUrl`, `finalizeDocumentUpload`, `getDocumentSignedDownloadUrl`, `deleteUserDocument`) and never embed `SUPABASE_SERVICE_ROLE_KEY`.

---

## 3. Supabase Dashboard & SQL Policy Setup ([storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql))

1. In Supabase Dashboard -> **Storage -> Buckets** (repeat for both Staging and Production Supabase projects — keep environments strictly isolated):
   - If creating a fresh **Staging** Supabase project, create the `documents` bucket first (with Public toggle **OFF**) and create any required media buckets (`profile-images`, `mentor-images`, `scholarship-banners`, `notification-images`, `admin-images`, `journey-covers`, `reference-resources`), or insert `documents` cleanly before running `storage_policies.sql`:
     ```sql
     INSERT INTO storage.buckets (id, name, public)
     VALUES ('documents', 'documents', false)
     ON CONFLICT (id) DO NOTHING;
     ```
   - Ensure **Public bucket** toggle is **OFF** (`public = false`) on `documents`.
   - File size limit: `10 MB` (`10485760` bytes).
   - Allowed MIME types: `application/pdf`, `image/png`, `image/jpeg`.
2. In Supabase Dashboard -> **SQL Editor**, review and execute [storage_policies.sql](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/backend/supabase/storage_policies.sql):
   - Sets `public = false` on `documents`
   - Drops all permissive legacy `anon` and direct `authenticated` policies on `documents`
   - Applies `AS RESTRICTIVE` policies denying direct `anon` (`FOR ALL`) and `authenticated` (`SELECT`, `INSERT`, `UPDATE`, `DELETE`) operations on `documents`, leaving `service_role` Cloud Functions as the sole authorized broker.
3. Verify via SQL Editor:
   ```sql
   SELECT id, public, file_size_limit, allowed_mime_types
   FROM storage.buckets WHERE id = 'documents';
   ```

---

## 4. Signed URL Expiry & Client Behavior

- **Signed Upload TTL:** `300` seconds (`5` minutes).
- **Signed Download TTL:** `120` seconds (`2` minutes). Clients ([PrivateDocumentStorageService](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/data/lib/services/private_document_storage_service.dart), [DocumentsService](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/lib/services/documents_service.dart), and Admin [application_page.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/lib/admin/application_page.dart)) do **not** cache signed URLs in Firestore — a fresh signed URL is requested on every View/Download click so expired URLs never break subsequent views.
