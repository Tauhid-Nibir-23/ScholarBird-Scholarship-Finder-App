-- =============================================================================
-- Storage policies for the `reference-resources` Supabase bucket.
--
-- The ScholarBird Flutter app uploads admin-published sample documents
-- (SOPs, CVs, guides, …) to this bucket via the anon API key, then
-- writes the resulting public URL into the Firestore
-- `reference_resources` collection.
--
-- Run this whole block once inside Supabase → SQL Editor → New query.
--
-- Prerequisites:
--   1. Bucket `reference-resources` exists in Storage and is set to PUBLIC.
--   2. The legacy "anon" JWT (eyJhbGciOi...) is configured in the app's .env
--      as SUPABASE_ANON_KEY. New `sb_publishable_...` keys are NOT supported
--      by the Flutter SDK yet and will return 401.
--
-- After running, verify in Storage → Policies that 4 policies are listed for
-- `reference-resources` (select, insert, update, delete).
-- =============================================================================

-- 1) Public SELECT — required so the public URL returned by `getPublicUrl()`
--    is actually downloadable. Even with a public bucket the explicit
--    policy is needed when RLS is enforced.
drop policy if exists "Public read reference-resources" on storage.objects;
create policy "Public read reference-resources"
  on storage.objects
  for select
  to public
  using ( bucket_id = 'reference-resources' );

-- 2) Anon INSERT — admin picks a PDF, the app calls uploadBinary() and the
--    bytes need to land in the bucket under
--    reference-resources/{resourceId}/{timestamp}-{fileName}.
drop policy if exists "Anon insert reference-resources" on storage.objects;
create policy "Anon insert reference-resources"
  on storage.objects
  for insert
  to anon
  with check ( bucket_id = 'reference-resources' );

-- 3) Anon UPDATE — lets the admin re-upload / overwrite an existing object
--    without manually deleting it first.
drop policy if exists "Anon update reference-resources" on storage.objects;
create policy "Anon update reference-resources"
  on storage.objects
  for update
  to anon
  using ( bucket_id = 'reference-resources' )
  with check ( bucket_id = 'reference-resources' );

-- 4) Anon DELETE — required so the admin can remove a stale file when the
--    matching Firestore doc is deleted.
drop policy if exists "Anon delete reference-resources" on storage.objects;
create policy "Anon delete reference-resources"
  on storage.objects
  for delete
  to anon
  using ( bucket_id = 'reference-resources' );

-- =============================================================================
-- Sanity-check helper: lists every policy attached to the bucket. Run this
-- SELECT after the CREATE POLICY statements and you should see 4 rows.
-- =============================================================================
-- select policyname, cmd, roles
-- from pg_policies
-- where schemaname = 'storage'
--   and tablename  = 'objects'
--   and policyname like '%reference-resources%'
-- order by cmd;
