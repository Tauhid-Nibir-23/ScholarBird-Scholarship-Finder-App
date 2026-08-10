# Supabase Reference Resources — Schema & RLS

The Flutter client now reads / writes the **Reference Resources** library
entirely from Supabase (Postgres + Storage). Firestore is no longer
used for this feature. Run the SQL below in the Supabase SQL editor
**once** to provision the table, indexes, RLS policies, and the
optional download-count RPC.

## 1. Table

```sql
create table if not exists public.reference_resources (
  id              uuid primary key default gen_random_uuid(),
  title           text not null,
  description     text not null default '',
  category        text not null default 'other',
  file_url        text not null default '',
  file_type       text not null default 'pdf',
  thumbnail_url   text,
  author_name     text,
  tags            text[] not null default '{}',
  is_published    boolean not null default true,
  download_count  integer not null default 0,
  published_at    timestamptz,
  updated_at      timestamptz not null default now(),
  created_at      timestamptz not null default now()
);

-- The user-side library streams is_published=true rows ordered by
-- updated_at desc; this index matches that query exactly.
create index if not exists reference_resources_published_updated_idx
  on public.reference_resources (is_published, updated_at desc);

-- Category-chip filter: is_published + category + updated_at desc.
create index if not exists reference_resources_published_category_idx
  on public.reference_resources (is_published, category, updated_at desc);

-- Auto-touch updated_at on UPDATE so client writes don't have to.
create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_reference_resources_updated on public.reference_resources;
create trigger trg_reference_resources_updated
  before update on public.reference_resources
  for each row execute function public.touch_updated_at();
```

## 2. Optional — atomic download counter

```sql
create or replace function public.increment_reference_downloads(row_id uuid)
returns void language sql as $$
  update public.reference_resources
     set download_count = download_count + 1
   where id = row_id;
$$;

-- Allow the PostgREST layer to call it.
grant execute on function public.increment_reference_downloads(uuid) to anon, authenticated;
```

If the function isn't installed, the client falls back to a
read-modify-write update.

## 3. Row-Level Security

The Flutter app authenticates students with Firebase Auth and admins
through the same `users/{uid}.role == 'admin'` claim. Supabase RLS
can't read Firebase tokens, so we trust the Supabase **anon** role for
all reads and use the service role key on the server side for writes
(handled by the admin client). For a fully anon-key deployment, mirror
the same policies the app already enforced on Firestore:

```sql
alter table public.reference_resources enable row level security;

-- Anyone can read published entries; drafts are admin-only.
drop policy if exists "reference_resources read published" on public.reference_resources;
create policy "reference_resources read published"
  on public.reference_resources
  for select
  to anon, authenticated
  using (
    is_published = true
    or auth.jwt() ->> 'role' = 'admin'
  );

-- Admins (signed in with the Supabase admin role claim) own writes.
drop policy if exists "reference_resources admin write" on public.reference_resources;
create policy "reference_resources admin write"
  on public.reference_resources
  for all
  to authenticated
  using (auth.jwt() ->> 'role' = 'admin')
  with check (auth.jwt() ->> 'role' = 'admin');
```

If you don't issue Supabase JWTs at all, leave the policies on but use
the **service_role** key server-side (not embedded in the app). The
simplest setup for this project is to disable RLS until you wire up a
real Supabase auth provider:

```sql
alter table public.reference_resources disable row level security;
```

## 4. Storage bucket

The `reference-resources` bucket is already created. Make sure it is
**Public** so the public URLs returned by `getPublicUrl` resolve
without a signed token. If it's private, switch it in
Storage → reference-resources → Settings → "Public bucket" = ON.

## 5. Roll-back

If anything goes wrong, drop the new objects:

```sql
drop table if exists public.reference_resources cascade;
drop function if exists public.increment_reference_downloads(uuid);
```

…and revert the Flutter files to the previous commit. Firestore
fall-back code is no longer compiled in.
