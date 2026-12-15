-- Carpool chat image messages: private Storage bucket + nullable image_path.
-- NEW FILE after 20261214120000. Do not edit earlier migrations. Do not apply
-- this to any remote DB from CI.
-- CI applies it only to ephemeral Postgres (supabase/tests/run-carpool-rls.sh).
-- NOT applied to the live project.
--
-- CI Postgres has no storage schema. The test harness creates a minimal stub
-- (supabase/tests/storage_stub.sql) before this file; this migration never
-- creates storage. Hosted Supabase already has storage.buckets / objects.
--
-- Messages: text, image, or both. image_path must live under that trip's
-- folder. Reuses private.carpool_is_participant (owner or booked rider) and
-- private.carpool_trip_chat_open (same rule as carpool_messages INSERT:
-- status in open/full/in_progress).
-- carpool_messages is already published for chat; adding a column is fine.
-- Add nothing new to Realtime. No explicit BEGIN/COMMIT.
-- Trigger functions get no EXECUTE grant (this file does not replace guards).
-- Lock order, privacy offset, and coarse labels are untouched.
--
-- L1/L2: new CHECKs are enforced immediately. Live carpool_messages has 0 rows.
-- L4: bucket file_size_limit 5 MB + allowed_mime_types are the server-side
-- Storage checks; INSERT also requires metadata mimetype/contentType.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'carpool-chat-images',
  'carpool-chat-images',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
  set public = false,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

-- Same full path regex for INSERT and SELECT: <uuid>/<uuid>.jpg|jpeg|png|webp
create or replace function private.carpool_chat_image_path_ok(p_name text)
returns boolean
language sql
immutable
parallel safe
set search_path = ''
as $$
  select p_name is not null
    and p_name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpe?g|png|webp)$';
$$;

-- Parse trip folder only after the shared regex matches.
create or replace function private.carpool_chat_image_trip_id(p_name text)
returns uuid
language plpgsql
immutable
set search_path = ''
as $$
begin
  if not private.carpool_chat_image_path_ok(p_name) then
    return null;
  end if;
  return pg_catalog.split_part(p_name, '/', 1)::uuid;
end;
$$;

-- Per-user per-trip rolling-hour upload cap. Change the returned integer.
create or replace function private.carpool_chat_image_upload_limit()
returns int
language sql
immutable
parallel safe
set search_path = ''
as $$
  select 20;
$$;

comment on function private.carpool_chat_image_upload_limit() is
  'Max carpool-chat-images objects per auth.uid() per trip folder per rolling hour. Change this constant.';

create or replace function private.carpool_chat_storage_participant(p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  trip uuid;
begin
  trip := private.carpool_chat_image_trip_id(p_name);
  if trip is null then
    return false;
  end if;
  return private.carpool_is_participant(trip);
end;
$$;

comment on function private.carpool_chat_storage_participant(text) is
  'SECURITY DEFINER. True when the object path matches uuid/uuid.ext and auth.uid() is owner or booked rider of that trip folder.';

-- Same chat-open rule as carpool_messages INSERT, plus the hourly cap.
-- VOLATILE: takes pg_advisory_xact_lock(user+trip) so the cap is strict under
-- concurrency. The lock lives in this INSERT's transaction (WITH CHECK), which
-- is sound: waiters re-count after the holder commits.
-- Distinct RAISE so the client can map cap vs closed-chat (not a generic RLS deny).
create or replace function private.carpool_chat_storage_can_insert(p_name text)
returns boolean
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  trip uuid;
  uid uuid;
  n int;
  c_window constant interval := interval '1 hour';
  c_lock_class constant int := 81215120;
begin
  trip := private.carpool_chat_image_trip_id(p_name);
  if trip is null then
    return false;
  end if;
  if not private.carpool_is_participant(trip) then
    return false;
  end if;
  if not private.carpool_trip_chat_open(trip) then
    raise exception 'carpool_chat_closed';
  end if;
  uid := (select auth.uid());
  if uid is null then
    return false;
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    c_lock_class,
    pg_catalog.hashtext(uid::text || '/' || trip::text)
  );
  select count(*)::int into n
    from storage.objects o
   where o.bucket_id = 'carpool-chat-images'
     and o.name like trip::text || '/%'
     and o.created_at > pg_catalog.now() - c_window
     and o.owner is not distinct from uid;
  if n >= private.carpool_chat_image_upload_limit() then
    raise exception 'carpool_chat_image_cap';
  end if;
  return true;
end;
$$;

comment on function private.carpool_chat_storage_can_insert(text) is
  'SECURITY DEFINER, VOLATILE. Participant + carpool_trip_chat_open + advisory-locked hourly cap. Raises carpool_chat_closed / carpool_chat_image_cap.';

revoke all on function private.carpool_chat_image_path_ok(text) from public, anon;
grant execute on function private.carpool_chat_image_path_ok(text) to authenticated;
revoke all on function private.carpool_chat_image_trip_id(text) from public, anon;
grant execute on function private.carpool_chat_image_trip_id(text) to authenticated;
revoke all on function private.carpool_chat_image_upload_limit() from public, anon;
grant execute on function private.carpool_chat_image_upload_limit() to authenticated;
revoke all on function private.carpool_chat_storage_participant(text) from public, anon;
grant execute on function private.carpool_chat_storage_participant(text) to authenticated;
revoke all on function private.carpool_chat_storage_can_insert(text) from public, anon;
grant execute on function private.carpool_chat_storage_can_insert(text) to authenticated;

drop policy if exists "carpool_chat_images_select_participants" on storage.objects;
create policy "carpool_chat_images_select_participants"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'carpool-chat-images'
    and (select private.carpool_chat_image_path_ok(name))
    and (select private.carpool_chat_storage_participant(name))
  );

drop policy if exists "carpool_chat_images_insert_participants" on storage.objects;
create policy "carpool_chat_images_insert_participants"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'carpool-chat-images'
    and (select private.carpool_chat_image_path_ok(name))
    and coalesce(metadata->>'mimetype', metadata->>'contentType')
      in ('image/jpeg', 'image/png', 'image/webp')
    and (select private.carpool_chat_storage_can_insert(name))
  );

-- No UPDATE policy (nobody). No DELETE policy (none). Anon has no policy.
-- Deleting storage.objects rows does not delete hosted files. Cleanup uses
-- the Storage API + SUPABASE_SERVICE_ROLE_KEY via apps/server
-- POST /internal/carpool-chat-images/cleanup (not pg_cron).

alter table public.carpool_messages
  add column if not exists image_path text;

comment on column public.carpool_messages.image_path is
  'Object path in private bucket carpool-chat-images: <trip_id>/<uuid>.jpg|jpeg|png|webp. Null = text-only.';

alter table public.carpool_messages
  drop constraint if exists carpool_messages_body_check;

alter table public.carpool_messages
  alter column body drop not null;

alter table public.carpool_messages
  drop constraint if exists carpool_messages_has_body_or_image;
alter table public.carpool_messages
  add constraint carpool_messages_has_body_or_image
  check (
    image_path is not null
    or (body is not null and char_length(btrim(body)) >= 1)
  );

alter table public.carpool_messages
  drop constraint if exists carpool_messages_body_len;
alter table public.carpool_messages
  add constraint carpool_messages_body_len
  check (body is null or char_length(body) <= 1000);

alter table public.carpool_messages
  drop constraint if exists carpool_messages_image_path_trip;
alter table public.carpool_messages
  add constraint carpool_messages_image_path_trip
  check (
    image_path is null
    or image_path ~ (
      '^'
      || trip_id::text
      || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpe?g|png|webp)$'
    )
  );

grant insert (trip_id, sender_id, body, image_path)
  on table public.carpool_messages to authenticated;

-- After image_path exists: list unreferenced objects and objects whose trip
-- folder is gone, both only after p_grace (24h). Does not delete files.
create or replace function private.carpool_list_chat_image_orphans(p_grace interval)
returns table (name text)
language sql
stable
security definer
set search_path = ''
as $$
  select o.name
    from storage.objects o
   where o.bucket_id = 'carpool-chat-images'
     and o.created_at < pg_catalog.now() - p_grace
     and (
       not exists (
         select 1 from public.carpool_messages m
          where m.image_path = o.name
       )
       or not exists (
         select 1 from public.carpool_trips t
          where t.id::text = pg_catalog.split_part(o.name, '/', 1)
       )
     );
$$;

comment on function private.carpool_list_chat_image_orphans(interval) is
  'SECURITY DEFINER. Names of carpool-chat-images objects older than p_grace with no carpool_messages.image_path, or whose trip folder is gone. Does not delete files.';

revoke all on function private.carpool_list_chat_image_orphans(interval)
  from public, anon, authenticated;

create or replace function private.carpool_chat_image_is_orphan(p_name text, p_grace interval)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
      from private.carpool_list_chat_image_orphans(p_grace) o
     where o.name = p_name
  );
$$;

comment on function private.carpool_chat_image_is_orphan(text, interval) is
  'SECURITY DEFINER. True when p_name is still an orphan under p_grace. Cleanup re-checks before Storage API delete.';

revoke all on function private.carpool_chat_image_is_orphan(text, interval)
  from public, anon, authenticated;

create or replace function public.carpool_list_chat_image_orphans()
returns table (name text)
language sql
stable
security definer
set search_path = ''
as $$
  select o.name
    from private.carpool_list_chat_image_orphans(interval '24 hours') as o;
$$;

comment on function public.carpool_list_chat_image_orphans() is
  'Service-role RPC (grants only). Lists orphan chat-image names (24h grace). apps/server deletes files via the Storage API.';

revoke all on function public.carpool_list_chat_image_orphans()
  from public, anon, authenticated;
grant execute on function public.carpool_list_chat_image_orphans() to service_role;

create or replace function public.carpool_chat_image_is_orphan(p_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select private.carpool_chat_image_is_orphan(p_name, interval '24 hours');
$$;

comment on function public.carpool_chat_image_is_orphan(text) is
  'Service-role RPC (grants only). Re-check one object before Storage API delete.';

revoke all on function public.carpool_chat_image_is_orphan(text)
  from public, anon, authenticated;
grant execute on function public.carpool_chat_image_is_orphan(text) to service_role;
