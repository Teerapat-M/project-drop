-- Minimal storage schema for CI/ephemeral Postgres. Test harness only.
-- Never applied to the live project. Never created from a migration.
-- Hosted Supabase already has storage.buckets / storage.objects; this file
-- exists because vanilla Postgres in CI does not.
-- Applied by supabase/tests/run-carpool-rls.sh after shim.sql, before
-- 20261215120000_carpool_chat_images.sql so that migration can INSERT the
-- bucket and attach storage.objects policies.
--
-- L9: GRANT UPDATE and DELETE to authenticated (and the usual roles) so the
-- RLS policies themselves are what block those commands — not table privileges.

create schema if not exists storage;

grant usage on schema storage to authenticated, service_role;

create table if not exists storage.buckets (
  id text primary key,
  name text not null unique,
  public boolean not null default false,
  file_size_limit bigint,
  allowed_mime_types text[]
);

create table if not exists storage.objects (
  id uuid primary key default gen_random_uuid(),
  bucket_id text not null references storage.buckets (id),
  name text not null,
  owner uuid,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (bucket_id, name)
);

-- Hosted Storage sets owner on insert. Mirror that so the hourly cap can count.
create or replace function storage.objects_set_owner()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.owner is null then
    new.owner := (select auth.uid());
  end if;
  return new;
end;
$$;

drop trigger if exists objects_set_owner on storage.objects;
create trigger objects_set_owner
  before insert on storage.objects
  for each row execute function storage.objects_set_owner();

revoke all on function storage.objects_set_owner() from public, anon, authenticated;

alter table storage.objects enable row level security;
alter table storage.objects force row level security;

revoke all on table storage.buckets from public, anon, authenticated;
revoke all on table storage.objects from public, anon, authenticated;
grant select, insert, update, delete on table storage.objects to authenticated;
grant all on table storage.buckets to service_role;
grant all on table storage.objects to service_role;

-- Anon: no USAGE was granted above; no table privileges; no policies TO anon.
