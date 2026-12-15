-- Minimal storage schema for CI/ephemeral Postgres. Test harness only.
-- Never applied to the live project. Never created from a migration.
-- Hosted Supabase already has storage.buckets / storage.objects; this file
-- exists because vanilla Postgres in CI does not.
-- Applied by supabase/tests/run-carpool-rls.sh after shim.sql, before
-- 20261215120000_carpool_chat_images.sql so that migration can INSERT the
-- bucket and attach storage.objects policies.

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

alter table storage.objects enable row level security;
alter table storage.objects force row level security;

revoke all on table storage.buckets from public, anon, authenticated;
revoke all on table storage.objects from public, anon, authenticated;
grant select, insert on table storage.objects to authenticated;
grant all on table storage.buckets to service_role;
grant all on table storage.objects to service_role;

-- Anon: no USAGE was granted above; no table privileges; no policies TO anon.
