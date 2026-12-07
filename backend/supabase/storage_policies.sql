-- ============================================================================
-- ScholarBird Supabase Private Storage Policies (`documents` bucket & media)
-- ============================================================================
-- Architecture:
--   ScholarBird authenticates end-users via Firebase Auth (`scholarbird-6b7f3`),
--   NOT native Supabase Auth (`auth.role() == 'anon'` on raw client requests).
--   Therefore, direct `anon` or client-supplied UID policies CANNOT safely
--   enforce Firebase ownership on `documents`.
--
-- Security Model Enforced Below:
--   1. The `documents` bucket (Passports, National IDs, CVs, SOPs,
--      Transcripts, Certificates, IELTS/TOEFL, Recommendations) is STRICTLY PRIVATE
--      (`public = false`), limited to 10 MB and explicit document/image MIME types.
--   2. ALL direct `anon` and `authenticated` SELECT/INSERT/UPDATE/DELETE access
--      to `storage.objects` in bucket `documents` is revoked / denied.
--   3. All upload authorization, signed download URL minting (120s TTL), and
--      deletion happen exclusively server-side through authenticated Firebase
--      Cloud Functions (`createDocumentUploadUrl`, `finalizeDocumentUpload`,
--      `getDocumentSignedDownloadUrl`, `deleteUserDocument`) using the
--      server-only `SUPABASE_SERVICE_ROLE_KEY` after verifying Firebase ID token,
--      account status, rate limits, and Firestore ownership / admin / moderator
--      authorization.
--   4. Updating/overwriting existing `documents` objects directly is disabled.
-- ============================================================================

-- 1. Enforce Private Bucket & Strict MIME / Size Limits on `documents`
UPDATE storage.buckets
SET
  public = false,
  file_size_limit = 10485760, -- 10 MB hard ceiling
  allowed_mime_types = ARRAY[
    'application/pdf',
    'image/png',
    'image/jpeg'
  ]
WHERE id = 'documents';

-- 2. Maintain Size / MIME Hardening on Intentionally Public Media Buckets
UPDATE storage.buckets
SET
  file_size_limit = 5242880, -- 5 MB
  allowed_mime_types = ARRAY[
    'image/jpeg',
    'image/png',
    'image/webp'
  ]
WHERE id IN (
  'profile-images',
  'mentor-images',
  'scholarship-banners',
  'notification-images',
  'admin-images',
  'journey-covers'
);

UPDATE storage.buckets
SET
  file_size_limit = 15728640, -- 15 MB for reference PDF guides
  allowed_mime_types = ARRAY[
    'application/pdf',
    'image/jpeg',
    'image/png'
  ]
WHERE id = 'reference-resources';

-- 3. Drop All Permissive Legacy / Direct Policies on `documents`
DROP POLICY IF EXISTS "Allow anon inserts documents" ON storage.objects;
DROP POLICY IF EXISTS "Allow anon updates documents" ON storage.objects;
DROP POLICY IF EXISTS "Allow anon deletes documents" ON storage.objects;
DROP POLICY IF EXISTS "Allow anon selects documents" ON storage.objects;
DROP POLICY IF EXISTS "Public Access" ON storage.objects;
DROP POLICY IF EXISTS "Users read own documents" ON storage.objects;
DROP POLICY IF EXISTS "Users upload own documents" ON storage.objects;
DROP POLICY IF EXISTS "Users delete own documents" ON storage.objects;
DROP POLICY IF EXISTS "Deny direct anon access documents" ON storage.objects;
DROP POLICY IF EXISTS "Deny direct client writes documents" ON storage.objects;
DROP POLICY IF EXISTS "Deny direct client updates documents" ON storage.objects;
DROP POLICY IF EXISTS "Deny direct client deletes documents" ON storage.objects;

-- 4. Explicit Defense-in-Depth Deny Policies on `storage.objects` for `documents`
--    Note: Supabase `service_role` bypasses RLS cleanly for Cloud Functions
--    minting short-lived signed upload/download URLs, while `anon` and generic
--    `authenticated` callers are blocked at Postgres RLS level.
CREATE POLICY "Deny direct anon access documents"
  ON storage.objects
  AS RESTRICTIVE
  FOR ALL
  TO anon
  USING (bucket_id <> 'documents')
  WITH CHECK (bucket_id <> 'documents');

CREATE POLICY "Deny direct authenticated reads documents"
  ON storage.objects
  AS RESTRICTIVE
  FOR SELECT
  TO authenticated
  USING (bucket_id <> 'documents');

CREATE POLICY "Deny direct authenticated writes documents"
  ON storage.objects
  AS RESTRICTIVE
  FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id <> 'documents');

CREATE POLICY "Deny direct authenticated updates documents"
  ON storage.objects
  AS RESTRICTIVE
  FOR UPDATE
  TO authenticated
  USING (bucket_id <> 'documents')
  WITH CHECK (bucket_id <> 'documents');

CREATE POLICY "Deny direct authenticated deletes documents"
  ON storage.objects
  AS RESTRICTIVE
  FOR DELETE
  TO authenticated
  USING (bucket_id <> 'documents');

-- ----------------------------------------------------------------------------
-- Verification Query (run in Supabase SQL Editor after applying):
--   SELECT id, name, public, file_size_limit, allowed_mime_types
--   FROM storage.buckets WHERE id = 'documents';
--   -- Expected: public = false, file_size_limit = 10485760
-- ----------------------------------------------------------------------------
