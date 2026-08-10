-- Supabase schema for the Reference Resources library.
-- The Flutter client streams this table from PostgREST, so the table
-- must exist in the `public` schema or the library returns:
--   PostgrestException(message: Could not find the table
--   'public.reference_resources' in the schema cache, code: PGRST205)
--
-- Run this file ONCE in the Supabase SQL editor, then reload the
-- Reference Resources page. See docs/SUPABASE_REFERENCE_RESOURCES.md
-- for the matching RLS and storage policies.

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

-- User-side library query: is_published=true order by updated_at desc.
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

-- Optional atomic download counter (used by the client when present).
create or replace function public.increment_reference_downloads(row_id uuid)
returns void language sql as $$
  update public.reference_resources
     set download_count = download_count + 1
   where id = row_id;
$$;

grant execute on function public.increment_reference_downloads(uuid) to anon, authenticated;

-- The Flutter client uses `.stream(primaryKey: ['id'])`. Add this table to
-- Supabase Realtime so the admin library and student library refresh without
-- reopening the app. Safe to run more than once.
do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'reference_resources'
  ) then
    execute 'alter publication supabase_realtime add table public.reference_resources';
  end if;
end $$;