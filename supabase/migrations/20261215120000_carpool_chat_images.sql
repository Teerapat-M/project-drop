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
-- folder. Reuses private.carpool_is_participant (owner or booked rider).
-- carpool_messages is already published for chat; adding a column is fine.
-- Add nothing new to Realtime. No explicit BEGIN/COMMIT.
-- Trigger functions get no EXECUTE grant (this file does not replace guards).
-- Lock order, privacy offset, and coarse labels are untouched.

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

-- Parse <trip_id>/<uuid>.<ext> and reuse the existing participant helper.
-- SECURITY DEFINER + search_path '' so storage RLS can call it as invoker.
create or replace function private.carpool_chat_storage_participant(p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  folder text;
  trip uuid;
begin
  if p_name is null then
    return false;
  end if;
  folder := pg_catalog.split_part(p_name, '/', 1);
  if folder is null or folder = '' then
    return false;
  end if;
  begin
    trip := folder::uuid;
  exception
    when invalid_text_representation then
      return false;
  end;
  return private.carpool_is_participant(trip);
end;
$$;

comment on function private.carpool_chat_storage_participant(text) is
  'SECURITY DEFINER. True when auth.uid() is owner or booked rider of the trip folder in a carpool-chat-images object path.';

revoke all on function private.carpool_chat_storage_participant(text) from public, anon;
grant execute on function private.carpool_chat_storage_participant(text) to authenticated;

drop policy if exists "carpool_chat_images_select_participants" on storage.objects;
create policy "carpool_chat_images_select_participants"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'carpool-chat-images'
    and (select private.carpool_chat_storage_participant(name))
  );

drop policy if exists "carpool_chat_images_insert_participants" on storage.objects;
create policy "carpool_chat_images_insert_participants"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'carpool-chat-images'
    and name ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpe?g|png|webp)$'
    and (select private.carpool_chat_storage_participant(name))
  );

-- No UPDATE policy (nobody). No DELETE policy (none). Anon has no policy.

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
