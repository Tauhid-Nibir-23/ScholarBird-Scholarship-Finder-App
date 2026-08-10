-- RLS policies for the `public.reference_resources` table.
-- The ScholarBird Flutter app authenticates students with Firebase Auth
-- and admins through the same `users/{uid}.role == 'admin'` claim.
-- Supabase RLS cannot read Firebase tokens, so we trust the Supabase
-- `anon` role for both reads and writes and rely on the
-- `reference-resources` storage bucket being public.
--
-- Run this file ONCE in the Supabase SQL editor after
-- `db/reference_resources_schema.sql`. Without these policies the
-- admin's "Upload PDF" save will fail with:
--   PostgrestException(42501 new row violates row-level security
--   policy for table "reference_resources")

alter table public.reference_resources enable row level security;

-- Anyone (anon + authenticated) can read rows. Drafts are filtered
-- client-side by the admin / user views; if you want server-side
-- draft hiding later, tighten `using` to `is_published = true`.
drop policy if exists "reference_resources read" on public.reference_resources;
create policy "reference_resources read"
  on public.reference_resources
  for select
  to anon, authenticated
  using ( true );

-- Admins perform INSERT/UPDATE/DELETE through the anon JWT. Mirror the
-- storage-bucket policies: trust the anon role for writes.
drop policy if exists "reference_resources insert" on public.reference_resources;
create policy "reference_resources insert"
  on public.reference_resources
  for insert
  to anon, authenticated
  with check ( true );

drop policy if exists "reference_resources update" on public.reference_resources;
create policy "reference_resources update"
  on public.reference_resources
  for update
  to anon, authenticated
  using ( true )
  with check ( true );

drop policy if exists "reference_resources delete" on public.reference_resources;
create policy "reference_resources delete"
  on public.reference_resources
  for delete
  to anon, authenticated
  using ( true );

-- Sanity-check: list every policy attached to the table. Expect 4
-- rows (select / insert / update / delete) after the script runs.
-- select policyname, cmd, roles
-- from pg_policies
-- where schemaname = 'public'
--   and tablename  = 'reference_resources'
-- order by cmd;