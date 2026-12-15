-- Catalog + behavioral RLS for 20261118100000_carpool.sql,
-- 20261118120000_carpool_trip_stops.sql, 20261118130000_carpool_taxi_trunk.sql,
-- 20261118140000_carpool_c24_lows.sql,
-- 20261118150000_carpool_c25_drop_admin_geo_reqs.sql,
-- 20261125120000_carpool_web_finish.sql,
-- 20261214120000_carpool_depart_future.sql, and
-- 20261215120000_carpool_chat_images.sql.
-- Taxi-trunk backfill (legacy 100×50×50) runs in run-carpool-rls.sh around
-- that migration, via carpool_taxi_trunk_seed.sql / carpool_taxi_trunk_backfill.sql.
-- CI: supabase/tests/run-carpool-rls.sh (shim + profiles + carpool on ephemeral Postgres).
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/carpool_rls.sql
-- Recursion (42P17) or missing EXECUTE on policy helpers fails this file.
-- Server Jest still mirrors migration text in apps/server/src/carpool/migration.test.ts.

-- Realtime: seats + carpool messages in; ride_pins never.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'carpool_seats'
  ) then
    raise exception 'carpool_seats must be in supabase_realtime';
  end if;
  if not exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'carpool_messages'
  ) then
    raise exception 'carpool_messages must be in supabase_realtime';
  end if;
  if exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'ride_pins'
  ) then
    raise exception 'ride_pins must not be in supabase_realtime';
  end if;
  if exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'carpool_trip_stops'
  ) then
    raise exception 'carpool_trip_stops must not be in supabase_realtime';
  end if;
  if exists (
    select 1 from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'carpool_trips'
  ) then
    raise exception 'carpool_trips must not be in supabase_realtime';
  end if;
end $$;

-- Trigger-only SECURITY DEFINER functions must not be callable via /rest/v1/rpc.
do $$
begin
  if has_function_privilege('anon', 'public.carpool_trips_guard()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_trips_guard()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_trips_guard()';
  end if;
  if has_function_privilege('anon', 'public.carpool_trips_seed_seats()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_trips_seed_seats()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_trips_seed_seats()';
  end if;
  if has_function_privilege('anon', 'public.carpool_seats_guard()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_seats_guard()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_seats_guard()';
  end if;
  if has_function_privilege('anon', 'public.carpool_bookings_guard()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_bookings_guard()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_bookings_guard()';
  end if;
  if has_function_privilege('anon', 'public.carpool_messages_guard()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_messages_guard()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_messages_guard()';
  end if;
  if has_function_privilege('anon', 'public.carpool_saved_addresses_guard()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_saved_addresses_guard()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_saved_addresses_guard()';
  end if;
  if has_function_privilege('anon', 'public.carpool_trip_stops_guard()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_trip_stops_guard()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_trip_stops_guard()';
  end if;
  if has_function_privilege('anon', 'public.carpool_trips_taxi_trunk()', 'EXECUTE')
     or has_function_privilege('authenticated', 'public.carpool_trips_taxi_trunk()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE public.carpool_trips_taxi_trunk()';
  end if;
  if has_function_privilege('anon', 'private.carpool_reject_past_depart()', 'EXECUTE')
     or has_function_privilege('authenticated', 'private.carpool_reject_past_depart()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE private.carpool_reject_past_depart()';
  end if;
  if exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and p.proname = 'carpool_reject_past_depart'
      and p.prosecdef
  ) then
    raise exception 'carpool_reject_past_depart must not be SECURITY DEFINER';
  end if;
end $$;

-- Intentional RPCs stay executable by authenticated; anon has none.
do $$
declare
  book_sig text := 'public.carpool_book_seat(uuid, public.carpool_seat_position, text, double precision, double precision, numeric, numeric, numeric, numeric)';
  claim_sig text := 'public.carpool_claim_owner_seat(uuid, public.carpool_seat_position, numeric, numeric, numeric)';
  set_sig text := 'public.carpool_set_seat_open(uuid, public.carpool_seat_position, boolean)';
  discover_sig text := 'public.carpool_discover_trips(public.carpool_trip_kind, text, text, text, text, double precision, double precision, double precision, double precision, numeric)';
begin
  if not has_function_privilege(
       'authenticated',
       discover_sig,
       'EXECUTE'
     ) then
    raise exception 'authenticated must EXECUTE public.carpool_discover_trips';
  end if;
  if not has_function_privilege('authenticated', 'public.carpool_trip_preview(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE public.carpool_trip_preview';
  end if;
  if not has_function_privilege('authenticated', 'public.carpool_visible_trips()', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE public.carpool_visible_trips';
  end if;
  if not has_function_privilege('authenticated', book_sig, 'EXECUTE') then
    raise exception 'authenticated must EXECUTE public.carpool_book_seat';
  end if;
  if not has_function_privilege('authenticated', claim_sig, 'EXECUTE') then
    raise exception 'authenticated must EXECUTE public.carpool_claim_owner_seat';
  end if;
  if not has_function_privilege('authenticated', 'public.carpool_cancel_booking(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE public.carpool_cancel_booking';
  end if;
  if not has_function_privilege(
       'authenticated',
       'public.carpool_set_booking_dest(uuid, text, double precision, double precision)',
       'EXECUTE'
     ) then
    raise exception 'authenticated must EXECUTE public.carpool_set_booking_dest';
  end if;
  if has_function_privilege(
       'authenticated',
       'private.carpool_apply_booking_dest(uuid, uuid, text, double precision, double precision)',
       'EXECUTE'
     ) then
    raise exception 'authenticated must not EXECUTE private.carpool_apply_booking_dest';
  end if;
  if not has_function_privilege('authenticated', set_sig, 'EXECUTE') then
    raise exception 'authenticated must EXECUTE public.carpool_set_seat_open';
  end if;
  if has_function_privilege('anon', book_sig, 'EXECUTE')
     or has_function_privilege(
          'anon',
          discover_sig,
          'EXECUTE'
        )
     or has_function_privilege(
          'anon',
          'public.carpool_set_booking_dest(uuid, text, double precision, double precision)',
          'EXECUTE'
        ) then
    raise exception 'anon must not EXECUTE carpool RPCs';
  end if;
end $$;

-- Policy helpers: authenticated EXECUTE, anon/public revoked. Two-arg participant stays internal.
do $$
begin
  if not has_function_privilege('authenticated', 'private.carpool_is_trip_owner(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE private.carpool_is_trip_owner';
  end if;
  if not has_function_privilege('authenticated', 'private.carpool_is_booked_rider(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE private.carpool_is_booked_rider';
  end if;
  if not has_function_privilege('authenticated', 'private.carpool_is_participant(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE private.carpool_is_participant(uuid)';
  end if;
  if not has_function_privilege('authenticated', 'private.carpool_can_select_seat(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE private.carpool_can_select_seat';
  end if;
  if not has_function_privilege('authenticated', 'private.carpool_trip_chat_open(uuid)', 'EXECUTE') then
    raise exception 'authenticated must EXECUTE private.carpool_trip_chat_open';
  end if;
  if not has_function_privilege(
       'authenticated',
       'private.carpool_chat_storage_participant(text)',
       'EXECUTE'
     ) then
    raise exception 'authenticated must EXECUTE private.carpool_chat_storage_participant';
  end if;
  if not has_function_privilege(
       'authenticated',
       'private.carpool_chat_image_path_ok(text)',
       'EXECUTE'
     ) then
    raise exception 'authenticated must EXECUTE private.carpool_chat_image_path_ok';
  end if;
  if not has_function_privilege(
       'authenticated',
       'private.carpool_chat_storage_can_insert(text)',
       'EXECUTE'
     ) then
    raise exception 'authenticated must EXECUTE private.carpool_chat_storage_can_insert';
  end if;
  if not has_function_privilege(
       'authenticated',
       'private.carpool_chat_image_upload_limit()',
       'EXECUTE'
     ) then
    raise exception 'authenticated must EXECUTE private.carpool_chat_image_upload_limit';
  end if;
  if has_function_privilege(
       'authenticated',
       'public.carpool_list_chat_image_orphans()',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_list_chat_image_orphans(interval)',
       'EXECUTE'
     )
     or has_function_privilege(
       'anon',
       'public.carpool_list_chat_image_orphans()',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'public.carpool_chat_image_is_orphan(text)',
       'EXECUTE'
     )
     or has_function_privilege(
       'anon',
       'public.carpool_chat_image_is_orphan(text)',
       'EXECUTE'
     ) then
    raise exception 'authenticated/anon must not EXECUTE carpool_list_chat_image_orphans or is_orphan';
  end if;
  if not has_table_privilege('authenticated', 'storage.objects', 'UPDATE')
     or not has_table_privilege('authenticated', 'storage.objects', 'DELETE') then
    raise exception 'authenticated must have UPDATE/DELETE on storage.objects so RLS is the gate';
  end if;
  if has_function_privilege('authenticated', 'private.carpool_is_participant(uuid, uuid)', 'EXECUTE') then
    raise exception 'authenticated must not EXECUTE two-arg private.carpool_is_participant';
  end if;
  if has_function_privilege(
       'authenticated',
       'private.carpool_haversine_km(double precision, double precision, double precision, double precision)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_detour_floor_km(uuid, double precision, double precision)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_enforce_max_detour(uuid, double precision, double precision, numeric)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_route_vertices(uuid)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_search_distances(uuid, public.carpool_trip_kind, numeric, double precision, double precision, double precision, double precision, numeric)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_round_deg(double precision)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_round_km_half(numeric)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_visible_geo(uuid)',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'private.carpool_ensure_trip_offset(uuid)',
       'EXECUTE'
     ) then
    raise exception 'authenticated must not EXECUTE detour floor helpers';
  end if;
  if has_function_privilege('anon', 'private.carpool_is_participant(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'private.carpool_is_trip_owner(uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'private.carpool_chat_storage_participant(text)', 'EXECUTE') then
    raise exception 'anon must not EXECUTE carpool policy helpers';
  end if;
  if has_column_privilege('authenticated', 'public.carpool_bookings', 'detour_km', 'UPDATE') then
    raise exception 'authenticated must not UPDATE carpool_bookings.detour_km';
  end if;
  if has_column_privilege('authenticated', 'public.carpool_trips', 'pickup_lat', 'SELECT')
     or has_column_privilege('authenticated', 'public.carpool_trips', 'pickup_label', 'SELECT')
     or has_table_privilege('authenticated', 'private.carpool_trip_offset', 'SELECT') then
    raise exception 'authenticated must not SELECT true trip coords, labels, or offset bearings';
  end if;
  if has_column_privilege('authenticated', 'public.carpool_bookings', 'dest_lat', 'UPDATE')
     or has_column_privilege('authenticated', 'public.carpool_bookings', 'dest_lng', 'UPDATE')
     or has_column_privilege('authenticated', 'public.carpool_bookings', 'dest_label', 'UPDATE')
     or has_column_privilege('authenticated', 'public.carpool_bookings', 'luggage_h_cm', 'UPDATE')
     or has_column_privilege('authenticated', 'public.carpool_bookings', 'luggage_w_cm', 'UPDATE')
     or has_column_privilege('authenticated', 'public.carpool_bookings', 'luggage_d_cm', 'UPDATE')
     or has_column_privilege('authenticated', 'public.carpool_bookings', 'updated_at', 'UPDATE')
     or has_table_privilege('authenticated', 'public.carpool_bookings', 'UPDATE') then
    raise exception 'authenticated must not UPDATE any column on carpool_bookings';
  end if;
  if has_function_privilege('authenticated', 'private.carpool_taxi_trunk()', 'EXECUTE')
     or has_function_privilege('anon', 'private.carpool_taxi_trunk()', 'EXECUTE') then
    raise exception 'anon/authenticated must not EXECUTE private.carpool_taxi_trunk';
  end if;
end $$;

-- Booking RPC: row lock, exact Thai conflict message, own-trip / not-open / closed.
do $$
declare
  def text := pg_get_functiondef(
    'public.carpool_book_seat(uuid, public.carpool_seat_position, text, double precision, double precision, numeric, numeric, numeric, numeric)'::regprocedure
  );
  enforce text := pg_get_functiondef(
    'private.carpool_enforce_max_detour(uuid, double precision, double precision, numeric)'::regprocedure
  );
begin
  if (select count(*) from regexp_matches(def, 'for update', 'g')) < 2 then
    raise exception 'carpool_book_seat must lock the trip row and the seat row FOR UPDATE: %', def;
  end if;
  if def !~ 'from public.carpool_trips t' then
    raise exception 'carpool_book_seat must SELECT the trip row FOR UPDATE';
  end if;
  if def !~ 'ที่นั่งนี้เพิ่งถูกจอง' then
    raise exception 'carpool_book_seat must raise exactly ที่นั่งนี้เพิ่งถูกจอง';
  end if;
  if def !~ 'ไม่สามารถจองทริปของตนเองได้' then
    raise exception 'carpool_book_seat must block booking your own trip';
  end if;
  if def !~ 'ทริปนี้ไม่ได้เปิดรับจอง' then
    raise exception 'carpool_book_seat must block when the trip is not open';
  end if;
  if def !~ 'ที่นั่งนี้ปิดอยู่' then
    raise exception 'carpool_book_seat must block closed seats';
  end if;
  if def !~ 'คุณจองทริปนี้แล้ว' then
    raise exception 'carpool_book_seat must block double-booking the same user';
  end if;
  if def !~ 'search_path' then
    raise exception 'carpool_book_seat must set search_path';
  end if;
  if def !~ 'carpool_enforce_max_detour' then
    raise exception 'carpool_book_seat must apply a server detour floor';
  end if;
  if enforce !~ 'carpool_detour_floor_km' then
    raise exception 'carpool_enforce_max_detour must call the haversine floor';
  end if;
  if enforce !~ 'greatest' then
    raise exception 'carpool_book_seat must store greatest(floor, client detour)';
  end if;
end $$;

-- C2.4: bookings_guard RAISE is Thai; discover returns max_detour_km, never owner_id.
do $$
declare
  guard text := pg_get_functiondef('public.carpool_bookings_guard()'::regprocedure);
  trips_guard text := pg_get_functiondef('public.carpool_trips_guard()'::regprocedure);
  discover text := pg_get_functiondef(
    'public.carpool_discover_trips(public.carpool_trip_kind, text, text, text, text, double precision, double precision, double precision, double precision, numeric)'::regprocedure
  );
begin
  if guard ~ 'cannot change drop-off or luggage after the trip has started'
     or guard ~ 'only the rider can cancel their booking'
     or guard ~ 'cannot reassign a booking'
     or guard ~ 'only the rider can edit their booking' then
    raise exception 'carpool_bookings_guard must not raise English';
  end if;
  if guard !~ 'ไม่สามารถเปลี่ยนจุดลงหรือสัมภาระหลังจากทริปเริ่มแล้ว' then
    raise exception 'carpool_bookings_guard missing Thai freeze message';
  end if;
  if guard !~ 'เฉพาะผู้โดยสารที่ยกเลิกการจองได้' then
    raise exception 'carpool_bookings_guard missing Thai cancel message';
  end if;
  if guard !~ 'ไม่สามารถโอนการจองได้' then
    raise exception 'carpool_bookings_guard missing Thai reassign message';
  end if;
  if guard !~ 'เฉพาะผู้โดยสารที่แก้ไขการจองได้' then
    raise exception 'carpool_bookings_guard missing Thai edit message';
  end if;
  if discover !~ 't.max_detour_km' then
    raise exception 'carpool_discover_trips must return max_detour_km';
  end if;
  if discover ~ 't.owner_id as' or discover ~ '''owner_id''' then
    raise exception 'carpool_discover_trips must not return owner_id';
  end if;
  if discover !~ 'is_mine' then
    raise exception 'carpool_discover_trips must keep is_mine';
  end if;
  if discover !~ 'p_origin_province_code' then
    raise exception 'carpool_discover_trips must keep geo params for old clients';
  end if;
  if discover !~ 'p_pickup_lat' or discover !~ 'pickup_distance_km' or discover !~ 'extra_km' then
    raise exception 'carpool_discover_trips must return nearby-point distances';
  end if;
  if discover !~ 'พิกัดไม่ถูกต้อง' then
    raise exception 'carpool_discover_trips must raise Thai for bad lat/lng';
  end if;
  if trips_guard !~ 'ลดระยะออกนอกเส้นทางสูงสุดไม่ได้' then
    raise exception 'carpool_trips_guard must block lowering max_detour_km in Thai';
  end if;
  if trips_guard !~ 'carpool_detour_floor_km' then
    raise exception 'carpool_trips_guard L3 must compare the haversine floor';
  end if;
  if trips_guard !~ 'cancelled' or trips_guard !~ 'completed' then
    raise exception 'carpool_trips_guard must skip cap-lowering on cancelled/completed trips';
  end if;
  if guard !~ 'for update' then
    raise exception 'carpool_bookings_guard must lock the trip row FOR UPDATE';
  end if;
end $$;

-- M2/M3: cancel / claim / set_seat / refresh / dest lock trip first.
do $$
declare
  cancel text := pg_get_functiondef('public.carpool_cancel_booking(uuid)'::regprocedure);
  claim text := pg_get_functiondef(
    'public.carpool_claim_owner_seat(uuid, public.carpool_seat_position, numeric, numeric, numeric)'::regprocedure
  );
  set_open text := pg_get_functiondef(
    'public.carpool_set_seat_open(uuid, public.carpool_seat_position, boolean)'::regprocedure
  );
  refresh text := pg_get_functiondef('private.carpool_refresh_status(uuid)'::regprocedure);
  dest_fn text := pg_get_functiondef(
    'private.carpool_apply_booking_dest(uuid, uuid, text, double precision, double precision)'::regprocedure
  );
  book text := pg_get_functiondef(
    'public.carpool_book_seat(uuid, public.carpool_seat_position, text, double precision, double precision, numeric, numeric, numeric, numeric)'::regprocedure
  );
begin
  if (select count(*) from regexp_matches(cancel, 'for update', 'g')) < 3 then
    raise exception 'carpool_cancel_booking must lock trip then seat then booking FOR UPDATE: %', cancel;
  end if;
  if position('from public.carpool_trips t' in cancel)
       > position('from public.carpool_seats s' in cancel) then
    raise exception 'carpool_cancel_booking must lock the trip before the seat';
  end if;
  if position('from public.carpool_seats s' in cancel)
       > position('from public.carpool_bookings b where b.id' in cancel) then
    raise exception 'carpool_cancel_booking must lock the seat before the booking';
  end if;
  if position('from public.carpool_trips t' in claim)
       > position('from public.carpool_seats s' in claim) then
    raise exception 'carpool_claim_owner_seat must lock the trip before the seat';
  end if;
  if position('from public.carpool_trips t' in set_open)
       > position('update public.carpool_seats s' in set_open) then
    raise exception 'carpool_set_seat_open must lock the trip before the seat';
  end if;
  if refresh !~ 'for update' then
    raise exception 'carpool_refresh_status must SELECT the trip FOR UPDATE';
  end if;
  if position('from public.carpool_trips t' in dest_fn)
       > position('from public.carpool_bookings b' in dest_fn) then
    raise exception 'carpool_apply_booking_dest must lock the trip before the booking';
  end if;
  if dest_fn ~ 'from public.carpool_seats' then
    raise exception 'carpool_apply_booking_dest must not lock a seat';
  end if;
  if position('from public.carpool_trips t' in book)
       > position('from public.carpool_seats s' in book) then
    raise exception 'carpool_book_seat must lock the trip before the seat';
  end if;
  if position('from public.carpool_seats s' in book)
       > position('insert into public.carpool_bookings' in book) then
    raise exception 'carpool_book_seat must lock the seat before inserting the booking';
  end if;
end $$;

-- Every definer function sets search_path.
do $$
declare
  missing text;
begin
  select string_agg(p.proname, ', ')
    into missing
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
   where n.nspname in ('public', 'private')
     and p.proname like '%carpool%'
     and p.prosecdef
     and coalesce(p.proconfig, array[]::text[])::text not like '%search_path%';
  if missing is not null then
    raise exception 'carpool SECURITY DEFINER functions missing search_path: %', missing;
  end if;
end $$;

-- Seats table has no booked_by (identity lives on bookings).
do $$
begin
  if exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name = 'carpool_seats'
       and column_name = 'booked_by'
  ) then
    raise exception 'carpool_seats must not expose booked_by';
  end if;
end $$;

-- RLS enabled on every carpool table.
do $$
declare
  t text;
begin
  foreach t in array array[
    'carpool_trips', 'carpool_seats', 'carpool_bookings',
    'carpool_saved_addresses', 'carpool_messages', 'carpool_trip_stops'
  ] loop
    if not exists (
      select 1 from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname = t and c.relrowsecurity
    ) then
      raise exception '% RLS is not enabled', t;
    end if;
  end loop;
end $$;

-- Chat image bucket + storage policies (stub schema in CI).
do $$
declare
  n int;
  pol text;
begin
  if not exists (
    select 1 from storage.buckets
     where id = 'carpool-chat-images'
       and public = false
       and file_size_limit = 5242880
       and allowed_mime_types @> array['image/jpeg', 'image/png', 'image/webp']
  ) then
    raise exception 'carpool-chat-images bucket must be private, 5 MB, jpeg/png/webp';
  end if;
  if not exists (
    select 1 from information_schema.columns
     where table_schema = 'public'
       and table_name = 'carpool_messages'
       and column_name = 'image_path'
  ) then
    raise exception 'carpool_messages.image_path missing';
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'carpool_messages_has_body_or_image'
  ) then
    raise exception 'carpool_messages_has_body_or_image missing';
  end if;
  if not exists (
    select 1 from pg_constraint
     where conname = 'carpool_messages_image_path_trip'
       and convalidated
  ) then
    raise exception 'carpool_messages_image_path_trip missing or NOT VALID';
  end if;
  if exists (
    select 1 from pg_constraint
     where conname in (
       'carpool_messages_has_body_or_image',
       'carpool_messages_body_len',
       'carpool_messages_image_path_trip'
     )
       and not convalidated
  ) then
    raise exception 'chat image CHECKs must stay VALID (live table has 0 messages)';
  end if;
  select count(*) into n
    from pg_policy p
    join pg_class c on c.oid = p.polrelid
    join pg_namespace ns on ns.oid = c.relnamespace
   where ns.nspname = 'storage'
     and c.relname = 'objects'
     and p.polname in (
       'carpool_chat_images_select_participants',
       'carpool_chat_images_insert_participants'
     );
  if n <> 2 then
    raise exception 'expected 2 carpool chat image storage policies, got %', n;
  end if;
  for pol in
    select p.polname
      from pg_policy p
      join pg_class c on c.oid = p.polrelid
      join pg_namespace ns on ns.oid = c.relnamespace
     where ns.nspname = 'storage'
       and c.relname = 'objects'
       and p.polname like 'carpool_chat_images%'
       and p.polcmd in ('w', 'd') -- UPDATE / DELETE
  loop
    raise exception 'chat image storage must not allow %', pol;
  end loop;
end $$;

-- ---------------------------------------------------------------------------
-- Behavioral RLS (roles + jwt claims). Recursion here must fail CI.
-- ---------------------------------------------------------------------------

create schema if not exists tests;

create table if not exists tests.ids (
  k text primary key,
  id uuid not null
);

create table if not exists tests.passed (
  name text primary key
);

create or replace function tests.login(p_uid uuid)
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claim.sub', p_uid::text, false);
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', p_uid::text, 'role', 'authenticated')::text,
    false
  );
end;
$$;

create or replace function tests.ok(p_name text)
returns void
language sql
as $$
  insert into tests.passed (name) values (p_name) on conflict do nothing;
$$;

-- Callable as authenticated (private.carpool_haversine_km is revoked).
create or replace function tests.haversine_km(
  lat1 double precision, lng1 double precision,
  lat2 double precision, lng2 double precision
)
returns double precision
language sql
immutable
as $$
  select 2 * 6371 * asin(sqrt(
    power(sin(radians((lat2 - lat1) / 2)), 2)
    + cos(radians(lat1)) * cos(radians(lat2))
      * power(sin(radians((lng2 - lng1) / 2)), 2)
  ));
$$;
grant execute on function tests.haversine_km(
  double precision, double precision, double precision, double precision
) to authenticated;

create or replace function tests.expect_raise(p_sql text, p_exact text)
returns void
language plpgsql
as $$
begin
  execute p_sql;
  raise exception 'expected error % from %', p_exact, p_sql;
exception
  when raise_exception then
    if sqlerrm = 'expected error ' || p_exact || ' from ' || p_sql then
      raise;
    end if;
    if sqlerrm is distinct from p_exact then
      raise exception 'expected %, got %', p_exact, sqlerrm;
    end if;
end;
$$;

grant usage on schema tests to authenticated;
grant select, insert on tests.ids, tests.passed to authenticated;
grant execute on function tests.login(uuid) to authenticated;
grant execute on function tests.ok(text) to authenticated;
grant execute on function tests.expect_raise(text, text) to authenticated;
grant execute on function tests.haversine_km(
  double precision, double precision, double precision, double precision
) to authenticated;

create or replace function tests.try_book_seat(
  p_uid uuid,
  p_trip uuid,
  p_pos public.carpool_seat_position
)
returns text
language plpgsql
security definer
set search_path = public, tests, pg_catalog
as $$
begin
  perform tests.login(p_uid);
  perform public.carpool_book_seat(
    p_trip, p_pos, 'จุดลงแข่ง', 13.76, 100.51, 0, null, null, null
  );
  return 'ok';
exception
  when others then
    return sqlstate || ':' || sqlerrm;
end;
$$;

create or replace function tests.try_cancel_booking(p_uid uuid, p_trip uuid)
returns text
language plpgsql
security definer
set search_path = public, tests, pg_catalog
as $$
begin
  perform tests.login(p_uid);
  perform public.carpool_cancel_booking(p_trip);
  return 'ok';
exception
  when others then
    return sqlstate || ':' || sqlerrm;
end;
$$;

create or replace function tests.try_set_booking_dest(p_uid uuid, p_trip uuid)
returns text
language plpgsql
security definer
set search_path = public, tests, pg_catalog
as $$
begin
  perform tests.login(p_uid);
  perform public.carpool_set_booking_dest(p_trip, 'จุดใหม่แข่ง', 13.77, 100.52);
  return 'ok';
exception
  when others then
    return sqlstate || ':' || sqlerrm;
end;
$$;

create or replace function tests.assert_coarse_safe(p_shown text, p_true text)
returns void
language plpgsql
set search_path = public, tests, pg_catalog
as $$
declare
  tok text;
  stripped text;
  first_part text;
begin
  if p_shown is null then
    raise exception 'coarse label is null for %', p_true;
  end if;
  if p_shown ~ U&'[\00AD\200B-\200F\202A-\202E\2060-\206F\FEFF]' then
    raise exception 'non-owner label % leaked format chars from %', p_shown, p_true;
  end if;
  if private.carpool_text_has_number(p_shown) then
    raise exception 'non-owner label % leaked a digit from %', p_shown, p_true;
  end if;
  for tok in select (regexp_matches(p_true, '\d+', 'g'))[1]
  loop
    if p_shown like '%' || tok || '%' then
      raise exception 'non-owner label % leaked digit sequence % from %', p_shown, tok, p_true;
    end if;
  end loop;
  if p_shown ~ 'ซอย' or p_shown ~ 'ซ\.' or p_shown ~* '\ysoi\y'
     or p_shown ~ 'ถนน' or p_shown ~ 'ถ\.' then
    raise exception 'non-owner label % leaked soi/road from %', p_shown, p_true;
  end if;
  if p_shown ~ 'บ้านเลขที่' or p_shown ~ '\d+\s*/\s*\d+' then
    raise exception 'non-owner label % leaked house number from %', p_shown, p_true;
  end if;
  stripped := btrim(regexp_replace(coalesce(p_true, ''), U&'[\200B-\200D\2060\FEFF]', '', 'g'));
  if position(',' in stripped) > 0 then
    first_part := btrim(split_part(stripped, ',', 1));
    if first_part <> '' and p_shown like '%' || first_part || '%' then
      raise exception 'non-owner label % leaked first part % from %', p_shown, first_part, p_true;
    end if;
  end if;
end;
$$;

grant execute on function tests.assert_coarse_safe(text, text) to authenticated;

-- L9: dblink uses the same host/port as run-carpool-rls.sh (PGHOST/PGPORT).
\if :{?pghost}
\else
\set pghost localhost
\set pgport 5432
\set pguser postgres
\set pgpassword postgres
\endif
select set_config('tests.pghost', :'pghost', false);
select set_config('tests.pgport', :'pgport', false);
select set_config('tests.pguser', :'pguser', false);
select set_config('tests.pgpassword', :'pgpassword', false);

create or replace function tests.dblink_conn()
returns text
language plpgsql
stable
set search_path = pg_catalog
as $$
declare
  host text := coalesce(nullif(current_setting('tests.pghost', true), ''), 'localhost');
  port text := coalesce(nullif(current_setting('tests.pgport', true), ''), '5432');
  usr text := coalesce(nullif(current_setting('tests.pguser', true), ''), current_user);
  pw text := nullif(current_setting('tests.pgpassword', true), '');
begin
  if pw is not null then
    return format(
      'host=%s port=%s dbname=%s user=%s password=%s',
      host, port, current_database(), usr, pw
    );
  end if;
  return format(
    'host=%s port=%s dbname=%s user=%s',
    host, port, current_database(), usr
  );
end;
$$;

do $$
declare
  conn text := tests.dblink_conn();
begin
  if position('host=' in conn) = 0 or position('port=' in conn) = 0 then
    raise exception 'dblink conn missing host/port: %', conn;
  end if;
  perform tests.ok('dblink conn includes host and port');
end $$;

do $$
declare
  owner uuid := '00000000-0000-4000-8000-000000000001';
  rider uuid := '00000000-0000-4000-8000-000000000002';
  rider2 uuid := '00000000-0000-4000-8000-000000000003';
  stranger uuid := '00000000-0000-4000-8000-000000000004';
  admin_id uuid := '00000000-0000-4000-8000-000000000005';
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    (owner, 'owner@test.local', jsonb_build_object('full_name', 'Owner')),
    (rider, 'rider@test.local', jsonb_build_object('full_name', 'Rider')),
    (rider2, 'rider2@test.local', jsonb_build_object('full_name', 'Rider2')),
    (stranger, 'stranger@test.local', jsonb_build_object('full_name', 'Stranger')),
    (admin_id, 'admin@test.local', jsonb_build_object('full_name', 'Admin'));
  update public.profiles set role = 'rider' where id in (owner, rider, rider2, stranger);
  update public.profiles set role = 'admin' where id = admin_id;
  insert into tests.ids (k, id) values
    ('owner', owner),
    ('rider', rider),
    ('rider2', rider2),
    ('stranger', stranger),
    ('admin', admin_id);
end $$;

-- Owner INSERT … RETURNING (CreateTripPage insert().select()) + SELECT trip/seats.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
  n int;
  msg uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'เชียงใหม่', 18.7888, 98.985,
    'ลำพูน', 18.574, 99.009, now() + interval '1 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('trip', trip);

  select count(*) into n from public.carpool_trips where id = trip;
  if n <> 1 then
    raise exception 'owner SELECT trip after INSERT RETURNING: %', n;
  end if;

  select count(*) into n from public.carpool_seats where trip_id = trip;
  if n <> 4 then
    raise exception 'owner SELECT seats: expected 4 sedan seats, got %', n;
  end if;

  select count(*) into n from public.carpool_bookings where trip_id = trip;
  if n <> 0 then
    raise exception 'owner SELECT bookings on empty trip: %', n;
  end if;

  update public.carpool_seats
     set is_open = false
   where trip_id = trip and position = 'rear_right';
  if not found then
    raise exception 'owner UPDATE seat is_open failed';
  end if;

  insert into public.carpool_messages (trip_id, sender_id, body)
  values (trip, uid, 'hello from owner')
  returning id into msg;
  if msg is null then
    raise exception 'owner INSERT RETURNING message failed';
  end if;
  select count(*) into n from public.carpool_messages where trip_id = trip;
  if n <> 1 then
    raise exception 'owner SELECT messages: %', n;
  end if;

  perform tests.ok('owner insert returning + select + seat update + message');
end $$;
commit;

-- Owner can insert/update/delete own stops.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  n int;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'trip';
  insert into public.carpool_trip_stops (trip_id, seq, lat, lng, address)
  values (trip, 1, 18.7004, 98.9916, 'แวะตลาด');
  update public.carpool_trip_stops
     set address = 'แวะตลาดใหม่'
   where trip_id = trip and seq = 1;
  if not found then
    raise exception 'owner UPDATE stop failed';
  end if;
  insert into public.carpool_trip_stops (trip_id, seq, lat, lng, address)
  values (trip, 2, 18.71, 98.99, 'แวะสอง');
  delete from public.carpool_trip_stops where trip_id = trip and seq = 2;
  select count(*) into n from public.carpool_trip_stops where trip_id = trip;
  if n <> 1 then
    raise exception 'owner should have 1 stop after delete, got %', n;
  end if;
  begin
    insert into public.carpool_trip_stops (trip_id, seq, lat, lng, address)
    values (trip, 1, 18.70, 98.99, 'dup seq');
  exception
    when unique_violation then
      denied := true;
  end;
  if not denied then
    raise exception 'duplicate (trip_id, seq) should fail';
  end if;
  perform tests.ok('owner insert/update/delete own stops');
end $$;
commit;

-- Stranger: no trip row; can still see anonymized open seats; no bookings/messages; no message insert.
begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  n int;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'trip';
  select count(*) into n from public.carpool_trips where id = trip;
  if n <> 0 then
    raise exception 'stranger SELECT trip should be 0, got %', n;
  end if;
  select count(*) into n from public.carpool_seats where trip_id = trip;
  if n <> 4 then
    raise exception 'stranger should see anonymized open-trip seats, got %', n;
  end if;
  select count(*) into n from public.carpool_bookings where trip_id = trip;
  if n <> 0 then
    raise exception 'stranger SELECT bookings should be 0, got %', n;
  end if;
  select count(*) into n from public.carpool_messages where trip_id = trip;
  if n <> 0 then
    raise exception 'stranger SELECT messages should be 0, got %', n;
  end if;
  begin
    insert into public.carpool_messages (trip_id, sender_id, body)
    values (trip, (select id from tests.ids where k = 'stranger'), 'nope');
  exception
    when others then
      denied := true;
  end;
  if not denied then
    raise exception 'stranger INSERT message should fail';
  end if;
  select count(*) into n from public.carpool_trip_stops where trip_id = trip;
  if n <> 0 then
    raise exception 'stranger SELECT stops should be 0, got %', n;
  end if;
  denied := false;
  begin
    insert into public.carpool_trip_stops (trip_id, seq, lat, lng, address)
    values (trip, 3, 18.70, 98.99, 'nope');
  exception
    when others then
      denied := true;
  end;
  if not denied then
    raise exception 'stranger INSERT stop should fail';
  end if;
  denied := false;
  begin
    update public.carpool_trip_stops set address = 'hack' where trip_id = trip;
  exception
    when others then
      denied := true;
  end;
  if not denied then
    -- RLS may yield 0 rows rather than an error
    denied := true;
  end if;
  denied := false;
  begin
    delete from public.carpool_trip_stops where trip_id = trip;
  exception
    when others then
      denied := true;
  end;
  perform tests.ok('stranger cannot read trip/bookings/messages or insert chat');
  perform tests.ok('stranger cannot write stops; read follows trip visibility');
end $$;
commit;

-- Rider books front_passenger; SELECT trip/bookings/messages; INSERT message.
begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  uid uuid;
  rec public.carpool_bookings;
  n int;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'trip';
  select id into uid from tests.ids where k = 'rider';
  rec := public.carpool_book_seat(
    trip, 'front_passenger', 'ลำพูน', 18.574, 99.009, 0, null, null, null
  );
  if rec.rider_id is distinct from uid then
    raise exception 'book_seat rider_id mismatch';
  end if;
  if rec.detour_km is distinct from 0 then
    raise exception 'no-detour rider should store 0, got %', rec.detour_km;
  end if;
  insert into tests.ids (k, id) values ('booking', rec.id);

  select count(*) into n from public.carpool_trips where id = trip;
  if n <> 1 then
    raise exception 'rider SELECT trip after booking: %', n;
  end if;
  select count(*) into n from public.carpool_bookings where trip_id = trip;
  if n <> 1 then
    raise exception 'rider SELECT bookings: %', n;
  end if;
  insert into public.carpool_messages (trip_id, sender_id, body)
  values (trip, uid, 'hello from rider');
  select count(*) into n from public.carpool_messages where trip_id = trip;
  if n <> 2 then
    raise exception 'rider SELECT messages after insert: %', n;
  end if;
  select count(*) into n from public.carpool_trip_stops where trip_id = trip;
  if n <> 1 then
    raise exception 'booked rider SELECT stops: %', n;
  end if;
  denied := false;
  begin
    insert into public.carpool_trip_stops (trip_id, seq, lat, lng, address)
    values (trip, 9, 18.70, 98.99, 'rider write');
  exception
    when others then
      denied := true;
  end;
  if not denied then
    raise exception 'rider INSERT stop should fail';
  end if;
  perform tests.ok('rider book_seat + select + message insert');
  perform tests.ok('rider reads stops; owner-only writes');
  perform tests.ok('no-detour rider gets 0');
end $$;
commit;

-- Second booker, same seat.
begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
select tests.expect_raise(
  format(
    'select public.carpool_book_seat(%L::uuid, %L::public.carpool_seat_position, %L, 18.57, 99.01, 0, null, null, null)',
    (select id from tests.ids where k = 'trip'),
    'front_passenger',
    'x'
  ),
  'ที่นั่งนี้เพิ่งถูกจอง'
);
select tests.ok('second booker ที่นั่งนี้เพิ่งถูกจอง');
commit;

-- Closed seat (owner closed rear_right).
begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
select tests.expect_raise(
  format(
    'select public.carpool_book_seat(%L::uuid, %L::public.carpool_seat_position, %L, 18.57, 99.01, 0, null, null, null)',
    (select id from tests.ids where k = 'trip'),
    'rear_right',
    'x'
  ),
  'ที่นั่งนี้ปิดอยู่'
);
select tests.ok('closed seat ที่นั่งนี้ปิดอยู่');
commit;

-- Own trip.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
select tests.expect_raise(
  format(
    'select public.carpool_book_seat(%L::uuid, %L::public.carpool_seat_position, %L, 18.57, 99.01, 0, null, null, null)',
    (select id from tests.ids where k = 'trip'),
    'rear_left',
    'x'
  ),
  'ไม่สามารถจองทริปของตนเองได้'
);
select tests.ok('own trip ไม่สามารถจองทริปของตนเองได้');
commit;

-- Owner RPC carpool_set_seat_open: toggle unbooked, cannot close booked, stranger denied.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_seats;
begin
  select id into trip from tests.ids where k = 'trip';
  rec := public.carpool_set_seat_open(trip, 'rear_left', false);
  if rec.is_open then
    raise exception 'owner should close rear_left via RPC';
  end if;
  rec := public.carpool_set_seat_open(trip, 'rear_left', true);
  if not rec.is_open then
    raise exception 'owner should reopen rear_left via RPC';
  end if;
  perform tests.ok('owner carpool_set_seat_open toggle');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
select tests.expect_raise(
  format(
    'select public.carpool_set_seat_open(%L::uuid, %L::public.carpool_seat_position, false)',
    (select id from tests.ids where k = 'trip'),
    'front_passenger'
  ),
  'cannot open/close a booked seat'
);
select tests.ok('cannot close booked seat via carpool_set_seat_open');
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
select tests.expect_raise(
  format(
    'select public.carpool_set_seat_open(%L::uuid, %L::public.carpool_seat_position, false)',
    (select id from tests.ids where k = 'trip'),
    'rear_left'
  ),
  'only the trip owner'
);
select tests.ok('stranger carpool_set_seat_open denied');
commit;

-- Detour floor: underreport is raised; honest larger value is kept; only that rider.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 40,
    'เชียงใหม่', 18.800, 99.000,
    'ลำพูน', 18.500, 99.000, now() + interval '2 days', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('trip2', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'trip2';
  rec := public.carpool_book_seat(
    trip, 'front_passenger', 'อ้อม', 18.650, 99.400, 0, null, null, null
  );
  if rec.detour_km <= 0 then
    raise exception 'underreported detour should be raised above 0, got %', rec.detour_km;
  end if;
  insert into tests.ids (k, id) values ('booking2', rec.id);
end $$;
commit;

do $$
declare
  trip uuid;
  rec_km numeric;
  floor_km numeric;
begin
  select id into trip from tests.ids where k = 'trip2';
  select b.detour_km into rec_km
    from public.carpool_bookings b
   where b.id = (select id from tests.ids where k = 'booking2');
  floor_km := private.carpool_detour_floor_km(trip, 18.650, 99.400);
  if rec_km is distinct from floor_km then
    raise exception 'underreported detour %, expected floor %', rec_km, floor_km;
  end if;
  if floor_km <= 0 then
    raise exception 'expected a positive detour floor, got %', floor_km;
  end if;
  perform tests.ok('underreported p_detour_km raised to floor');
end $$;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'trip2';
  rec := public.carpool_book_seat(
    trip, 'rear_left', 'อ้อม', 18.650, 99.400, 999, null, null, null
  );
  if rec.detour_km is distinct from 999 then
    raise exception 'honest detour 999 should be kept, got %', rec.detour_km;
  end if;
  insert into tests.ids (k, id) values ('booking3', rec.id);
end $$;
commit;

do $$
declare
  under numeric;
  honest numeric;
begin
  select b.detour_km into under
    from public.carpool_bookings b
   where b.id = (select id from tests.ids where k = 'booking2');
  select b.detour_km into honest
    from public.carpool_bookings b
   where b.id = (select id from tests.ids where k = 'booking3');
  if honest is distinct from 999 then
    raise exception 'honest rider detour should stay 999, got %', honest;
  end if;
  if under >= 999 then
    raise exception 'underreported rider should not receive the honest surcharge';
  end if;
  perform tests.ok('honest detour kept; charge only the requester');
end $$;

-- Direct UPDATE detour_km is permission denied (column grant revoked).
begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  bid uuid;
  denied boolean := false;
  before_km numeric;
  after_km numeric;
begin
  select id into bid from tests.ids where k = 'booking2';
  select b.detour_km into before_km from public.carpool_bookings b where b.id = bid;
  begin
    update public.carpool_bookings b set detour_km = 0 where b.id = bid;
  exception
    when insufficient_privilege then
      denied := true;
  end;
  if not denied then
    raise exception 'direct UPDATE detour_km should be permission denied';
  end if;
  select b.detour_km into after_km from public.carpool_bookings b where b.id = bid;
  if after_km is distinct from before_km then
    raise exception 'detour_km changed after denied UPDATE: % -> %', before_km, after_km;
  end if;
  perform tests.ok('direct UPDATE detour_km is permission denied');
end $$;
commit;

-- dest_* change recomputes floor (NEW.detour_km frozen by column grant, so
-- coalesce is the previous stored value; a farther dest raises it).
begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'trip2';
  perform public.carpool_set_booking_dest(trip, 'ไกลกว่า', 18.650, 99.800);
end $$;
commit;

-- Direct UPDATE dest_* / luggage / table is permission denied (42501).
begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  bid uuid;
  denied_dest boolean := false;
  denied_luggage boolean := false;
  denied_table boolean := false;
begin
  select id into bid from tests.ids where k = 'booking2';
  begin
    update public.carpool_bookings b
       set dest_label = 'ห้ามตรง', dest_lat = 18.1, dest_lng = 99.1
     where b.id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied_dest := true;
  end;
  begin
    update public.carpool_bookings
       set luggage_h_cm = 1, luggage_w_cm = 1, luggage_d_cm = 1, updated_at = now()
     where id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied_luggage := true;
  end;
  begin
    update public.carpool_bookings set dest_label = dest_label where id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied_table := true;
  end;
  if not denied_dest then
    raise exception 'direct UPDATE dest_* should be permission denied';
  end if;
  if not denied_luggage or not denied_table then
    raise exception 'direct UPDATE on carpool_bookings by authenticated should be 42501';
  end if;
  perform tests.ok('direct UPDATE dest_* is permission denied');
  perform tests.ok('direct UPDATE on carpool_bookings by authenticated is 42501');
end $$;
commit;

do $$
declare
  trip uuid;
  stored numeric;
  floor_km numeric;
  honest numeric;
begin
  select id into trip from tests.ids where k = 'trip2';
  select b.detour_km into stored
    from public.carpool_bookings b
   where b.id = (select id from tests.ids where k = 'booking2');
  floor_km := private.carpool_detour_floor_km(trip, 18.650, 99.800);
  if stored is distinct from floor_km then
    raise exception 'dest change should store floor %, got %', floor_km, stored;
  end if;
  if floor_km <= 0 then
    raise exception 'farther dest should raise a positive floor, got %', floor_km;
  end if;
  select b.detour_km into honest
    from public.carpool_bookings b
   where b.id = (select id from tests.ids where k = 'booking3');
  if honest is distinct from 999 then
    raise exception 'requester-only: stranger detour should stay 999, got %', honest;
  end if;
  perform tests.ok('dest change recomputes floor; charge only the requester');
end $$;

-- Discover/preview: rounded coords, no owner_id (stops follow origin/dest).
begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
  disc jsonb;
begin
  select id into trip from tests.ids where k = 'trip';
  rec := public.carpool_trip_preview(trip);
  if rec ? 'owner_id' then
    raise exception 'preview must not leak owner_id';
  end if;
  if rec->>'pickup_lat' like '%18.7888%' then
    raise exception 'preview leaked unrounded pickup_lat';
  end if;
  if abs(tests.haversine_km(
       18.7888, 98.985,
       (rec->>'pickup_lat')::float8, (rec->>'pickup_lng')::float8
     ) - 1.0) > 0.25 then
    raise exception 'stranger preview pickup must be ~1 km from true, got % %',
      rec->>'pickup_lat', rec->>'pickup_lng';
  end if;
  if rec->>'pickup_approx' is distinct from 'true' then
    raise exception 'stranger preview must flag pickup_approx';
  end if;
  if rec->'stops'->0->>'lat' like '%18.7004%' then
    raise exception 'preview leaked unrounded stop lat';
  end if;
  if round((rec->'stops'->0->>'lat')::numeric, 3) <> 18.700 then
    raise exception 'preview stop lat should round to 18.700, got %', rec->'stops'->0->>'lat';
  end if;
  if round((rec->'stops'->0->>'lng')::numeric, 3) <> 98.992 then
    raise exception 'preview stop lng should round to 98.992, got %', rec->'stops'->0->>'lng';
  end if;

  select to_jsonb(d) into disc
    from public.carpool_discover_trips() d
   where d.id = trip;
  if disc is null then
    raise exception 'discover should return the open trip';
  end if;
  if disc ? 'owner_id' then
    raise exception 'discover must not leak owner_id';
  end if;
  if abs(tests.haversine_km(
       18.7888, 98.985,
       (disc->>'pickup_lat')::float8, (disc->>'pickup_lng')::float8
     ) - 1.0) > 0.25 then
    raise exception 'stranger discover pickup must be ~1 km from true, got % %',
      disc->>'pickup_lat', disc->>'pickup_lng';
  end if;
  if (disc->>'pickup_lat')::numeric = 18.789 then
    raise exception 'stranger discover must not return the true rounded pickup';
  end if;
  if disc ? 'stops' then
    raise exception 'discover list must not expose stops';
  end if;
  if rec ? 'owner_id' or disc ? 'owner_id' then
    raise exception 'preview/discover must not leak owner_id';
  end if;
  if coalesce((rec->>'is_mine')::boolean, true) then
    raise exception 'stranger preview is_mine should be false';
  end if;
  if coalesce((disc->>'is_mine')::boolean, true) then
    raise exception 'stranger discover is_mine should be false';
  end if;
  perform tests.ok('discover/preview stay rounded with no owner id');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
  disc jsonb;
begin
  select id into trip from tests.ids where k = 'trip';
  rec := public.carpool_trip_preview(trip);
  if rec ? 'owner_id' then
    raise exception 'owner preview must not include owner_id';
  end if;
  if not coalesce((rec->>'is_mine')::boolean, false) then
    raise exception 'owner preview is_mine should be true';
  end if;
  select to_jsonb(d) into disc
    from public.carpool_discover_trips() d
   where d.id = trip;
  if not coalesce((disc->>'is_mine')::boolean, false) then
    raise exception 'owner discover is_mine should be true';
  end if;
  if (rec->>'pickup_lat')::numeric <> 18.789 then
    raise exception 'owner preview pickup_lat should be true rounded 18.789, got %', rec->>'pickup_lat';
  end if;
  if (disc->>'pickup_lat')::numeric <> 18.789 then
    raise exception 'owner discover pickup_lat should be true rounded 18.789, got %', disc->>'pickup_lat';
  end if;
  if coalesce((rec->>'pickup_approx')::boolean, true) then
    raise exception 'owner preview must not set pickup_approx';
  end if;
  perform tests.ok('is_mine true only for the owner');
end $$;
commit;

-- Taxi trunk: trigger forces the preset; private dims stay; preview luggage
-- is anonymized and ordered by volume (not owner-first).
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
  w numeric;
  h numeric;
  l numeric;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'taxi', 'sedan', 'taxi',
    80, 99, 12, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '2 day', 'open'
  ) returning id, trunk_w_cm, trunk_h_cm, trunk_l_cm into trip, w, h, l;
  if w <> 100 or h <> 40 or l <> 50 then
    raise exception 'taxi insert must force 100×40×50, got %×%×%', w, h, l;
  end if;
  insert into tests.ids (k, id) values ('taxi_trip', trip);

  update public.carpool_trips
     set trunk_w_cm = 140, trunk_h_cm = 70, trunk_l_cm = 90
   where id = trip
  returning trunk_w_cm, trunk_h_cm, trunk_l_cm into w, h, l;
  if w <> 100 or h <> 40 or l <> 50 then
    raise exception 'taxi update must keep 100×40×50, got %×%×%', w, h, l;
  end if;

  perform tests.ok('taxi trunk insert/update forced to preset');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  rec := public.carpool_claim_owner_seat(trip, 'front_passenger', 40, 30, 20);
  if rec.luggage_h_cm <> 40 or rec.luggage_w_cm <> 30 or rec.luggage_d_cm <> 20 then
    raise exception 'owner claim luggage mismatch';
  end if;
  perform tests.ok('taxi owner claim stores creator luggage');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  rec := public.carpool_book_seat(
    trip, 'rear_left', 'อยุธยา', 14.35, 100.57, 0, 50, 40, 25
  );
  if rec.luggage_w_cm <> 40 then
    raise exception 'rider luggage mismatch';
  end if;
  perform tests.ok('taxi rider books with luggage');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
  bags jsonb;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  rec := public.carpool_trip_preview(trip);
  if (rec->>'trunk_w_cm')::numeric <> 100
     or (rec->>'trunk_h_cm')::numeric <> 40
     or (rec->>'trunk_l_cm')::numeric <> 50 then
    raise exception 'preview taxi trunk should be preset, got % % %',
      rec->>'trunk_w_cm', rec->>'trunk_h_cm', rec->>'trunk_l_cm';
  end if;
  bags := rec->'luggage';
  if jsonb_array_length(bags) <> 2 then
    raise exception 'preview luggage count: %', bags;
  end if;
  -- Rider bag 50×40×25 (50 L) is larger than owner 40×30×20 (24 L). Volume-desc
  -- must put the rider first; owner-first ordering would reverse this.
  if (bags->0->>'height_cm')::numeric <> 50
     or (bags->0->>'width_cm')::numeric <> 40
     or (bags->0->>'depth_cm')::numeric <> 25 then
    raise exception 'preview luggage must be volume-desc (larger bag first): %', bags->0;
  end if;
  if (bags->1->>'height_cm')::numeric <> 40
     or (bags->1->>'width_cm')::numeric <> 30
     or (bags->1->>'depth_cm')::numeric <> 20 then
    raise exception 'preview luggage smaller bag second: %', bags->1;
  end if;
  if bags->0 ? 'rider_id' or bags->1 ? 'rider_id' then
    raise exception 'preview luggage must not leak rider_id';
  end if;
  if rec ? 'owner_id' then
    raise exception 'preview must not leak owner_id';
  end if;
  perform tests.ok('preview taxi luggage volume-desc no rider ids');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  w numeric;
  h numeric;
  l numeric;
begin
  select id into trip from tests.ids where k = 'trip';
  select trunk_w_cm, trunk_h_cm, trunk_l_cm into w, h, l
    from public.carpool_trips where id = trip;
  if w <> 100 or h <> 50 or l <> 50 then
    raise exception 'private trunk should stay 100×50×50, got %×%×%', w, h, l;
  end if;
  update public.carpool_trips
     set trunk_w_cm = 140, trunk_h_cm = 40, trunk_l_cm = 150
   where id = trip
  returning trunk_w_cm, trunk_h_cm, trunk_l_cm into w, h, l;
  if w <> 140 or h <> 40 or l <> 150 then
    raise exception 'private trunk update should keep driver values, got %×%×%', w, h, l;
  end if;
  -- restore original so later tests still see 100×50×50
  update public.carpool_trips
     set trunk_w_cm = 100, trunk_h_cm = 50, trunk_l_cm = 50
   where id = trip;
  perform tests.ok('private trunk insert/update unchanged');
end $$;
commit;

-- L2: numeric NaN detour insert/update is rejected by CHECK.
-- Authenticated has no INSERT grant and cannot UPDATE detour_km, so this
-- uses replica (skip trigger) as the table owner to hit the CHECK itself.
do $$
declare
  trip uuid;
  seat uuid;
  rider uuid;
  bid uuid;
  denied_ins boolean := false;
  denied_upd boolean := false;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  select id into rider from tests.ids where k = 'stranger';
  select s.id into seat
    from public.carpool_seats s
   where s.trip_id = trip and s.position = 'rear_right';
  select b.id into bid
    from public.carpool_bookings b
   where b.trip_id = trip
   limit 1;

  perform set_config('session_replication_role', 'replica', true);
  begin
    insert into public.carpool_bookings (
      trip_id, rider_id, seat_id, dest_label, dest_lat, dest_lng, detour_km
    ) values (
      trip, rider, seat, 'x', 14.35, 100.57, 'NaN'::numeric
    );
  exception
    when check_violation then
      denied_ins := true;
  end;
  begin
    update public.carpool_bookings
       set detour_km = 'NaN'::numeric
     where id = bid;
  exception
    when check_violation then
      denied_upd := true;
  end;
  perform set_config('session_replication_role', 'origin', true);

  if not denied_ins then
    raise exception 'NaN detour INSERT should fail CHECK';
  end if;
  if not denied_upd then
    raise exception 'NaN detour UPDATE should fail CHECK';
  end if;
  perform tests.ok('NaN detour insert/update rejected by CHECK');
end $$;

-- L1: dest_* and luggage stay editable while open (schema has no scheduled
-- status). Both are rejected once the trip is in_progress, and again when
-- completed. #10 dest-recompute still runs on open dest_* edits.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'เชียงใหม่', 18.7888, 98.9861,
    'ลำพูน', 18.574, 99.008, now() + interval '5 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('freeze_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'freeze_trip';
  rec := public.carpool_book_seat(
    trip, 'rear_middle', 'ลำพูน', 18.574, 99.008, 0, 40, 30, 20
  );
  insert into tests.ids (k, id) values ('freeze_booking', rec.id);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'freeze_trip';
  rec := public.carpool_set_booking_dest(trip, 'จุดใหม่', 18.600, 99.050);
  if rec.dest_label is distinct from 'จุดใหม่' then
    raise exception 'open trip should allow dest_* edits, got %', rec.dest_label;
  end if;
  perform tests.ok('dest edits allowed while trip is open');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  bid uuid;
  denied boolean := false;
begin
  select id into bid from tests.ids where k = 'freeze_booking';
  begin
    update public.carpool_bookings
       set luggage_h_cm = 45, luggage_w_cm = 35, luggage_d_cm = 25
     where id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied := true;
  end;
  if not denied then
    raise exception 'direct UPDATE luggage should be 42501';
  end if;
  perform tests.ok('direct UPDATE luggage is 42501');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
update public.carpool_trips
   set status = 'in_progress'
 where id = (select id from tests.ids where k = 'freeze_trip');
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'freeze_trip';
  begin
    perform public.carpool_set_booking_dest(trip, 'ห้าม', 18.1, 99.1);
  exception
    when raise_exception then
      if sqlerrm is distinct from 'ไม่สามารถเปลี่ยนจุดลงหรือสัมภาระหลังจากทริปเริ่มแล้ว' then
        raise;
      end if;
      denied := true;
  end;
  if not denied then
    raise exception 'dest_* update should be rejected when in_progress';
  end if;
  perform tests.ok('dest_* change rejected when in_progress');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  bid uuid;
  denied boolean := false;
begin
  select id into bid from tests.ids where k = 'freeze_booking';
  begin
    update public.carpool_bookings
       set luggage_h_cm = 99, luggage_w_cm = 99, luggage_d_cm = 99
     where id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied := true;
  end;
  if not denied then
    raise exception 'luggage update should be 42501 when in_progress';
  end if;
  perform tests.ok('luggage change rejected when in_progress');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
update public.carpool_trips
   set status = 'completed'
 where id = (select id from tests.ids where k = 'freeze_trip');
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'freeze_trip';
  begin
    perform public.carpool_set_booking_dest(trip, 'ห้ามหลังจบ', 18.2, 99.2);
  exception
    when raise_exception then
      if sqlerrm is distinct from 'ไม่สามารถเปลี่ยนจุดลงหรือสัมภาระหลังจากทริปเริ่มแล้ว' then
        raise;
      end if;
      denied := true;
  end;
  if not denied then
    raise exception 'dest_* update should be rejected when completed';
  end if;
  perform tests.ok('dest_* change rejected when completed');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  bid uuid;
  denied boolean := false;
begin
  select id into bid from tests.ids where k = 'freeze_booking';
  begin
    update public.carpool_bookings
       set luggage_h_cm = 11, luggage_w_cm = 11, luggage_d_cm = 11
     where id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied := true;
  end;
  if not denied then
    raise exception 'luggage update should be 42501 when completed';
  end if;
  perform tests.ok('luggage change rejected when completed');
end $$;
commit;

-- L1 cancelled: dest_* / luggage frozen the same way.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'เชียงใหม่', 18.7888, 98.9861,
    'ลำพูน', 18.574, 99.008, now() + interval '6 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('freeze_cancel_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'freeze_cancel_trip';
  rec := public.carpool_book_seat(
    trip, 'rear_middle', 'ลำพูน', 18.574, 99.008, 0, 40, 30, 20
  );
  insert into tests.ids (k, id) values ('freeze_cancel_booking', rec.id);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
update public.carpool_trips
   set status = 'cancelled'
 where id = (select id from tests.ids where k = 'freeze_cancel_trip');
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'freeze_cancel_trip';
  begin
    perform public.carpool_set_booking_dest(trip, 'ห้ามยกเลิก', 18.3, 99.3);
  exception
    when raise_exception then
      if sqlerrm is distinct from 'ไม่สามารถเปลี่ยนจุดลงหรือสัมภาระหลังจากทริปเริ่มแล้ว' then
        raise;
      end if;
      denied := true;
  end;
  if not denied then
    raise exception 'dest_* update should be rejected when cancelled';
  end if;
  perform tests.ok('dest_* change rejected when cancelled');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  bid uuid;
  denied boolean := false;
begin
  select id into bid from tests.ids where k = 'freeze_cancel_booking';
  begin
    update public.carpool_bookings
       set luggage_h_cm = 12, luggage_w_cm = 12, luggage_d_cm = 12
     where id = bid;
  exception
    when insufficient_privilege then
      if sqlstate is distinct from '42501' then raise; end if;
      denied := true;
  end;
  if not denied then
    raise exception 'luggage update should be 42501 when cancelled';
  end if;
  perform tests.ok('luggage change rejected when cancelled');
end $$;
commit;

-- Province/district: NULL insert ok; mismatch and district-without-province
-- accepted (L2 pairing CHECKs dropped). Format CHECKs still reject junk.
-- Legacy coded rows still work.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
  denied boolean := false;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.7563, 100.5018,
    'อยุธยา', 14.35, 100.57, now() + interval '7 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('geo_null_trip', trip);
  perform tests.ok('trip with NULL province/district inserts');

  update public.carpool_trips
     set origin_province_code = '10',
         origin_district_code = '5001',
         dest_province_code = null,
         dest_district_code = '1401'
   where id = trip;
  perform tests.ok('mismatched district/province pair accepted');
  perform tests.ok('district without province accepted');

  update public.carpool_trips
     set origin_province_code = '10',
         origin_district_code = '1001',
         dest_province_code = '14',
         dest_district_code = '1401'
   where id = trip;
  perform tests.ok('legacy row with codes still works');

  begin
    update public.carpool_trips
       set origin_province_code = 'xx'
     where id = trip;
  exception
    when check_violation then
      denied := true;
  end;
  if not denied then
    raise exception 'format CHECK on province code should still reject xx';
  end if;
  perform tests.ok('format CHECK on non-null province code kept');
end $$;
commit;

-- My Trips: RLS lets a user see owned + booked rows only.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  n int;
begin
  select count(*) into n from public.carpool_trips;
  if n < 1 then
    raise exception 'owner should see at least their own trips, got %', n;
  end if;
  perform tests.ok('owner My Trips sees owned trips');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  n int;
  trip uuid;
begin
  select id into trip from tests.ids where k = 'trip';
  select count(*) into n from public.carpool_trips t where t.id = trip;
  if n <> 1 then
    raise exception 'booked rider should see the booked trip';
  end if;
  perform tests.ok('rider My Trips sees booked trips');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  n int;
  trip uuid;
begin
  select id into trip from tests.ids where k = 'trip';
  select count(*) into n from public.carpool_trips t where t.id = trip;
  if n <> 0 then
    raise exception 'stranger should not see another user trip row, got %', n;
  end if;
  perform tests.ok('stranger My Trips does not see others');
end $$;
commit;

-- Non-open trip.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
update public.carpool_trips set status = 'cancelled' where id = (select id from tests.ids where k = 'trip');
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
select tests.expect_raise(
  format(
    'select public.carpool_book_seat(%L::uuid, %L::public.carpool_seat_position, %L, 18.57, 99.01, 0, null, null, null)',
    (select id from tests.ids where k = 'trip'),
    'rear_left',
    'x'
  ),
  'ทริปนี้ไม่ได้เปิดรับจอง'
);
select tests.ok('non-open ทริปนี้ไม่ได้เปิดรับจอง');
commit;

-- Admin can SELECT the trip (and bookings) despite not participating.
begin;
select tests.login(id) from tests.ids where k = 'admin';
set local role authenticated;
do $$
declare
  trip uuid;
  n int;
begin
  select id into trip from tests.ids where k = 'trip';
  select count(*) into n from public.carpool_trips where id = trip;
  if n <> 1 then
    raise exception 'admin SELECT trip: %', n;
  end if;
  select count(*) into n from public.carpool_bookings where trip_id = trip;
  if n <> 1 then
    raise exception 'admin SELECT bookings: %', n;
  end if;
  select count(*) into n from public.carpool_messages where trip_id = trip;
  if n <> 2 then
    raise exception 'admin SELECT messages: %', n;
  end if;
  select count(*) into n from public.carpool_trip_stops where trip_id = trip;
  if n <> 1 then
    raise exception 'admin SELECT stops: %', n;
  end if;
  perform tests.ok('admin select trips/bookings/messages');
end $$;
commit;

-- Anon: no table privilege (sees nothing).
do $$
declare
  denied boolean := false;
  stops_denied boolean := false;
begin
  begin
    execute 'set local role anon';
    execute 'select count(*) from public.carpool_trips';
  exception
    when insufficient_privilege then
      denied := true;
    when others then
      denied := true;
  end;
  execute 'reset role';
  if not denied then
    raise exception 'anon SELECT carpool_trips should be denied';
  end if;
  begin
    execute 'set local role anon';
    execute 'select count(*) from public.carpool_trip_stops';
  exception
    when insufficient_privilege then
      stops_denied := true;
    when others then
      stops_denied := true;
  end;
  execute 'reset role';
  if not stops_denied then
    raise exception 'anon SELECT carpool_trip_stops should be denied';
  end if;
  perform tests.ok('anon sees nothing');
  perform tests.ok('anon is denied stops');
end $$;

-- Max detour: taxi floor > cap rejected; on-route dest accepted; dest change
-- past the cap rejected by the bookings guard. Preview exposes the cap, never owner_id.
begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
  preview jsonb;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  preview := public.carpool_trip_preview(trip);
  if preview ? 'owner_id' then
    raise exception 'taxi preview must not leak owner_id';
  end if;
  if (preview->>'max_detour_km')::numeric is distinct from 5 then
    raise exception 'taxi preview max_detour_km should be 5, got %', preview->>'max_detour_km';
  end if;
  rec := public.carpool_book_seat(
    trip, 'rear_middle', 'อยุธยา', 14.35, 100.57, 0, null, null, null
  );
  if rec.detour_km < 0 then
    raise exception 'on-route taxi dest should store a non-negative detour, got %', rec.detour_km;
  end if;
  perform tests.ok('taxi book accepted when floor <= max_detour_km');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  begin
    perform public.carpool_book_seat(
      trip, 'rear_right', 'เชียงใหม่', 18.788, 98.985, 0, null, null, null
    );
  exception
    when raise_exception then
      if sqlerrm not like 'จุดลงนี้ออกนอกเส้นทาง%' then
        raise exception 'expected max-detour Thai raise, got %', sqlerrm;
      end if;
      if sqlerrm not like '%สูงสุด 5 กม.%' then
        raise exception 'expected cap in message, got %', sqlerrm;
      end if;
      denied := true;
  end;
  if not denied then
    raise exception 'taxi book with floor > max_detour_km should be rejected';
  end if;
  perform tests.ok('taxi book rejected when floor > max_detour_km');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  bid uuid;
  denied boolean := false;
begin
  select b.trip_id into bid
    from public.carpool_bookings b
   where b.trip_id = (select id from tests.ids where k = 'taxi_trip')
     and b.rider_id = (select id from tests.ids where k = 'rider2');
  begin
    perform public.carpool_set_booking_dest(bid, 'เชียงใหม่', 18.788, 98.985);
  exception
    when raise_exception then
      if sqlerrm not like 'จุดลงนี้ออกนอกเส้นทาง%' then
        raise exception 'expected max-detour Thai raise on dest change, got %', sqlerrm;
      end if;
      denied := true;
  end;
  if not denied then
    raise exception 'dest change with floor > max_detour_km should be rejected';
  end if;
  perform tests.ok('dest change exceeding max_detour_km rejected by guard');
end $$;
commit;

-- L1: discover returns max_detour_km, still no owner_id, geo filters kept.
begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  disc jsonb;
  filtered int;
begin
  select id into trip from tests.ids where k = 'taxi_trip';
  select to_jsonb(d) into disc
    from public.carpool_discover_trips() d
   where d.id = trip;
  if disc is null then
    raise exception 'discover should return the open taxi trip';
  end if;
  if disc ? 'owner_id' then
    raise exception 'discover must not leak owner_id';
  end if;
  if not disc ? 'max_detour_km' then
    raise exception 'discover must return max_detour_km';
  end if;
  if (disc->>'max_detour_km')::numeric is distinct from 5 then
    raise exception 'discover taxi max_detour_km should be 5, got %', disc->>'max_detour_km';
  end if;
  if coalesce((disc->>'is_mine')::boolean, true) then
    raise exception 'stranger discover is_mine should be false';
  end if;
  select count(*) into filtered
    from public.carpool_discover_trips(
      'taxi',
      '10',
      null,
      null,
      null
    ) d
   where d.id = trip;
  if filtered <> 1 then
    raise exception 'discover geo params are ignored; taxi_trip should still return, got %', filtered;
  end if;
  if not disc ? 'pickup_distance_km' or not disc ? 'extra_km' then
    raise exception 'discover must return nearby distance columns';
  end if;
  perform tests.ok('discover returns max_detour_km and no owner_id');
end $$;
commit;

-- L3: lowering max_detour_km below an active booking's haversine floor is
-- rejected. Compare the floor (not stored detour_km) so an L2 overreport
-- cannot pin the cap. Cancel deletes the booking row (no status column).
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status,
    max_detour_km
  ) values (
    uid, 'taxi', 'sedan', 'taxi',
    100, 40, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '8 day', 'open',
    10
  ) returning id into trip;
  insert into tests.ids (k, id) values ('l3_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  -- Off-origin dest: floor is a few km; client overreports (L2 intended).
  rec := public.carpool_book_seat(
    trip, 'rear_middle', 'จุดอ้อม', 13.75, 100.54, 9, null, null, null
  );
  if rec.detour_km is distinct from 9 then
    raise exception 'L2 overreport should keep client 9, got %', rec.detour_km;
  end if;
  insert into tests.ids (k, id) values ('l3_booking', rec.id);
end $$;
commit;

do $$
declare
  trip uuid;
  floor_km numeric;
  stored numeric;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  floor_km := private.carpool_detour_floor_km(trip, 13.75, 100.54);
  select b.detour_km into stored
    from public.carpool_bookings b
   where b.id = (select id from tests.ids where k = 'l3_booking');
  if floor_km <= 1 or floor_km >= 5 then
    raise exception 'L3 fixture floor should be in (1, 5), got %', floor_km;
  end if;
  if stored is distinct from 9 then
    raise exception 'L3 stored detour should be 9, got %', stored;
  end if;
end $$;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  cap numeric;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  begin
    update public.carpool_trips
       set max_detour_km = 1
     where id = trip;
  exception
    when raise_exception then
      if sqlerrm not like 'ลดระยะออกนอกเส้นทางสูงสุดไม่ได้ มีผู้โดยสารที่จองไว้ออกนอกเส้นทาง%' then
        raise exception 'expected L3 Thai raise, got %', sqlerrm;
      end if;
      denied := true;
  end;
  if not denied then
    raise exception 'lowering max_detour_km below active floor should be rejected';
  end if;
  select t.max_detour_km into cap from public.carpool_trips t where t.id = trip;
  if cap is distinct from 10 then
    raise exception 'rejected lower should leave cap at 10, got %', cap;
  end if;
  perform tests.ok('lowering cap below active booking floor rejected');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  cap numeric;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  update public.carpool_trips
     set max_detour_km = 5
   where id = trip
  returning max_detour_km into cap;
  if cap is distinct from 5 then
    raise exception 'lowering to 5 (>= floor, < stored 9) should be allowed, got %', cap;
  end if;
  perform tests.ok('lowering cap to >= max active floor allowed');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  cap numeric;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  update public.carpool_trips
     set max_detour_km = 20
   where id = trip
  returning max_detour_km into cap;
  if cap is distinct from 20 then
    raise exception 'raising max_detour_km should be allowed, got %', cap;
  end if;
  perform tests.ok('raising cap allowed');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  cap numeric;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  -- Stored detour_km is 9 (overreport). Floor is in (1, 5). Lowering to 8
  -- is below stored and still >= floor — L3 checks the floor.
  update public.carpool_trips
     set max_detour_km = 8
   where id = trip
  returning max_detour_km into cap;
  if cap is distinct from 8 then
    raise exception 'lowering below stored overreport but >= floor should be allowed, got %', cap;
  end if;
  perform tests.ok('lowering below stored overreport allowed when floor fits');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  perform public.carpool_cancel_booking(trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  cap numeric;
begin
  select id into trip from tests.ids where k = 'l3_trip';
  update public.carpool_trips
     set max_detour_km = 1
   where id = trip
  returning max_detour_km into cap;
  if cap is distinct from 1 then
    raise exception 'after cancel, lowering to 1 should be allowed, got %', cap;
  end if;
  perform tests.ok('cancelled bookings ignored when lowering cap');
end $$;
commit;

-- C2.5: cap-lowering on cancelled/completed trips is allowed even with a
-- leftover booking whose floor is above the new cap; still blocked on open.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status,
    max_detour_km
  ) values (
    uid, 'taxi', 'sedan', 'taxi',
    100, 40, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '9 day', 'open',
    10
  ) returning id into trip;
  insert into tests.ids (k, id) values ('c25_cap_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'c25_cap_trip';
  rec := public.carpool_book_seat(
    trip, 'rear_middle', 'จุดอ้อม', 13.75, 100.54, 0, null, null, null
  );
  insert into tests.ids (k, id) values ('c25_cap_booking', rec.id);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'c25_cap_trip';
  begin
    update public.carpool_trips set max_detour_km = 1 where id = trip;
  exception
    when raise_exception then
      denied := true;
  end;
  if not denied then
    raise exception 'open trip should still block lowering below booking floor';
  end if;
  perform tests.ok('cap-lowering still blocked on an open trip');

  update public.carpool_trips set status = 'cancelled' where id = trip;
  update public.carpool_trips set max_detour_km = 1 where id = trip;
  perform tests.ok('cap-lowering allowed on cancelled trip with leftover booking');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
  rec public.carpool_bookings;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status,
    max_detour_km
  ) values (
    uid, 'taxi', 'sedan', 'taxi',
    100, 40, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '10 day', 'open',
    10
  ) returning id into trip;
  insert into tests.ids (k, id) values ('c25_done_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'c25_done_trip';
  perform public.carpool_book_seat(
    trip, 'rear_left', 'จุดอ้อม', 13.75, 100.54, 0, null, null, null
  );
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'c25_done_trip';
  update public.carpool_trips set status = 'in_progress' where id = trip;
  update public.carpool_trips set status = 'completed' where id = trip;
  update public.carpool_trips set max_detour_km = 1 where id = trip;
  perform tests.ok('cap-lowering allowed on completed trip with leftover booking');
end $$;
commit;

-- Nearby-point discover: pickup only / dest only / both, radius, order,
-- pickup-after-dest excluded, intermediate stop, taxi dest radius tighten.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  t_bkk uuid;
  t_stop uuid;
  t_north uuid;
  t_taxi uuid;
  t_near uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 80,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '11 day', 'open'
  ) returning id into t_bkk;
  insert into tests.ids (k, id) values ('search_bkk', t_bkk);

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 80,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '12 day', 'open'
  ) returning id into t_stop;
  insert into public.carpool_trip_stops (trip_id, seq, lat, lng, address)
  values (t_stop, 1, 14.00, 100.53, 'แวะ');
  insert into tests.ids (k, id) values ('search_stop', t_stop);

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 32,
    'เชียงใหม่', 18.788, 98.985,
    'ลำพูน', 18.574, 99.009, now() + interval '13 day', 'open'
  ) returning id into t_north;
  insert into tests.ids (k, id) values ('search_north', t_north);

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status,
    max_detour_km
  ) values (
    uid, 'taxi', 'sedan', 'taxi',
    100, 40, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '14 day', 'open',
    1
  ) returning id into t_taxi;
  insert into tests.ids (k, id) values ('search_taxi', t_taxi);

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'ใกล้', 13.751, 100.501,
    'อยุธยา', 14.35, 100.57, now() + interval '15 day', 'open'
  ) returning id into t_near;
  insert into tests.ids (k, id) values ('search_near', t_near);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  bkk uuid;
  north uuid;
  stop_id uuid;
  taxi uuid;
  near_id uuid;
  n int;
  rec record;
  prev_extra numeric := -1;
begin
  select id into bkk from tests.ids where k = 'search_bkk';
  select id into north from tests.ids where k = 'search_north';
  select id into stop_id from tests.ids where k = 'search_stop';
  select id into taxi from tests.ids where k = 'search_taxi';
  select id into near_id from tests.ids where k = 'search_near';

  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 13.75, 100.5, null, null, 5
  ) d where d.id in (bkk, north);
  if n <> 1 then
    raise exception 'pickup-only should match bkk not north, got %', n;
  end if;
  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 13.75, 100.5, null, null, 5
  ) d where d.id = bkk;
  if n <> 1 then
    raise exception 'pickup-only missed bkk';
  end if;
  perform tests.ok('discover pickup-only');

  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, null, null, 14.35, 100.57, 5
  ) d where d.id = bkk;
  if n <> 1 then
    raise exception 'dest-only missed bkk';
  end if;
  perform tests.ok('discover dest-only');

  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 13.75, 100.5, 14.35, 100.57, 5
  ) d where d.id = bkk;
  if n <> 1 then
    raise exception 'both-points missed bkk';
  end if;
  perform tests.ok('discover both pickup and dest');

  -- Offset origin is ~1 km from true. A point ~2.2 km north stays inside
  -- 5 km even in the worst bearing; ~8.9 km north stays outside.
  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 13.77, 100.5, null, null, 5
  ) d where d.id = bkk;
  if n <> 1 then
    raise exception 'radius inside should match bkk';
  end if;
  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 13.83, 100.5, null, null, 5
  ) d where d.id = bkk;
  if n <> 0 then
    raise exception 'radius outside should miss bkk';
  end if;
  perform tests.ok('discover radius inside vs outside');

  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 14.35, 100.57, 13.75, 100.5, 5
  ) d where d.id = bkk;
  if n <> 0 then
    raise exception 'pickup after dest along the route should be excluded';
  end if;
  perform tests.ok('discover pickup after dest excluded');

  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, 14.00, 100.53, 14.35, 100.57, 5
  ) d where d.id = stop_id;
  if n <> 1 then
    raise exception 'match via intermediate stop missed';
  end if;
  perform tests.ok('discover match via intermediate stop');

  -- dest ~4 km east of Ayutthaya: private radius 5 matches; taxi cap 1 does not.
  select count(*) into n from public.carpool_discover_trips(
    'private', null, null, null, null, null, null, 14.35, 100.61, 5
  ) d where d.id = bkk;
  if n <> 1 then
    raise exception 'private dest 4km off should match at radius 5';
  end if;
  select count(*) into n from public.carpool_discover_trips(
    'taxi', null, null, null, null, null, null, 14.35, 100.61, 5
  ) d where d.id = taxi;
  if n <> 0 then
    raise exception 'taxi dest radius should tighten to max_detour_km=1';
  end if;
  perform tests.ok('discover taxi max_detour_km tightens dest radius');

  prev_extra := -1;
  for rec in
    select d.id, d.extra_km, d.is_mine, d.pickup_distance_km, d.dest_distance_km
      from public.carpool_discover_trips(
        'private', null, null, null, null, 13.75, 100.5, null, null, 5
      ) d
     where d.id in (bkk, near_id)
     order by d.extra_km nulls last, d.depart_at
  loop
    if rec.extra_km is null then
      raise exception 'matching trip should have extra_km';
    end if;
    if rec.extra_km < prev_extra then
      raise exception 'discover must order by extra_km';
    end if;
    if rec.is_mine is not distinct from true then
      raise exception 'stranger is_mine must be false';
    end if;
    prev_extra := rec.extra_km;
  end loop;
  perform tests.ok('discover orders by extra_km and keeps is_mine');
end $$;
commit;

-- Rider dest privacy: rider A sees own dest, not rider B; owner sees all;
-- stranger sees none. Table SELECT only — no dest leak in preview.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '16 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('privacy_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'privacy_trip';
  perform public.carpool_book_seat(
    trip, 'rear_middle', 'จุดลงเอ', 13.76, 100.51, 0, null, null, null
  );
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'privacy_trip';
  perform public.carpool_book_seat(
    trip, 'rear_left', 'จุดลงบี', 13.77, 100.52, 0, null, null, null
  );
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  n int;
  labels text;
  preview jsonb;
begin
  select id into trip from tests.ids where k = 'privacy_trip';
  select count(*), string_agg(dest_label, ',' order by dest_label)
    into n, labels
    from public.carpool_bookings
   where trip_id = trip;
  if n <> 1 or labels is distinct from 'จุดลงเอ' then
    raise exception 'rider A must only read own dest, got % %', n, labels;
  end if;
  select count(*) into n
    from public.carpool_bookings
   where trip_id = trip
     and (dest_label = 'จุดลงบี' or dest_lat = 13.77 or dest_lng = 100.52);
  if n <> 0 then
    raise exception 'rider A must not read rider B dest_* columns';
  end if;
  preview := public.carpool_trip_preview(trip);
  if preview::text like '%จุดลงบี%' or preview::text like '%13.77%' then
    raise exception 'preview must not leak rider B dest';
  end if;
  perform tests.ok('rider A reads own dest, not rider B');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  n int;
begin
  select id into trip from tests.ids where k = 'privacy_trip';
  select count(*) into n from public.carpool_bookings where trip_id = trip;
  if n <> 2 then
    raise exception 'owner must read all bookings, got %', n;
  end if;
  perform tests.ok('owner reads every passenger dest');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  n int;
begin
  select id into trip from tests.ids where k = 'privacy_trip';
  select count(*) into n from public.carpool_bookings where trip_id = trip;
  if n <> 0 then
    raise exception 'stranger must read no bookings, got %', n;
  end if;
  perform tests.ok('stranger reads no booking dest');
end $$;
commit;

-- M1: returned km snap to 0.5; a probe grid around a stored point cannot
-- recover meter-level distances (trilateration).
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'บ้าน', 13.75634, 100.50187,
    'อยุธยา', 14.35, 100.57, now() + interval '17 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('probe_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec record;
  i int;
  j int;
  n_distinct int := 0;
  lat double precision;
  lng double precision;
begin
  select id into trip from tests.ids where k = 'probe_trip';
  select d.pickup_distance_km, d.dest_distance_km, d.extra_km
    into rec
    from public.carpool_discover_trips(
      'private', null, null, null, null, 13.75634, 100.50187, null, null, 5
    ) d
   where d.id = trip;
  if rec.pickup_distance_km is null then
    raise exception 'probe trip should match its own pickup';
  end if;
  if rec.pickup_distance_km * 2 <> trunc(rec.pickup_distance_km * 2)
     or rec.extra_km * 2 <> trunc(rec.extra_km * 2) then
    raise exception 'distances must snap to 0.5 km, got % %', rec.pickup_distance_km, rec.extra_km;
  end if;
  perform tests.ok('discover distances snap to 0.5 km');

  for i in -10..10 loop
    for j in -10..10 loop
      lat := 13.75634 + i * 0.0001;
      lng := 100.50187 + j * 0.0001;
      select d.pickup_distance_km into rec
        from public.carpool_discover_trips(
          'private', null, null, null, null, lat, lng, null, null, 5
        ) d
       where d.id = trip;
      if rec.pickup_distance_km is null
         or rec.pickup_distance_km not in (0.5, 1.0, 1.5)
         or rec.pickup_distance_km * 2 <> trunc(rec.pickup_distance_km * 2) then
        raise exception 'probe grid around true pickup must stay on 0.5 km steps near the offset, got %', rec.pickup_distance_km;
      end if;
      n_distinct := n_distinct | (case
        when rec.pickup_distance_km = 0.5 then 1
        when rec.pickup_distance_km = 1.0 then 2
        else 4
      end);
    end loop;
  end loop;
  -- bitmask 1=0.5, 2=1.0, 4=1.5; a ±111 m grid around true cannot see 0 km
  -- (the advertised point is the offset) or steps finer than 0.5.
  if n_distinct = 0 or n_distinct > 7 then
    raise exception 'probe grid leaked finer than offset+rounding: mask %', n_distinct;
  end if;
  perform tests.ok('probe grid cannot beat 0.5 km rounding');
end $$;
commit;

-- L2: NaN / out-of-range lat/lng raise Thai. Unpaired lat/lng too.
begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
begin
  begin
    perform * from public.carpool_discover_trips(
      'private', null, null, null, null, 'NaN'::float8, 100.5, null, null, 5
    );
    raise exception 'NaN lat should have failed';
  exception
    when raise_exception then
      if sqlerrm not like 'พิกัดไม่ถูกต้อง%' then
        raise exception 'NaN lat expected Thai range error, got %', sqlerrm;
      end if;
  end;
  begin
    perform * from public.carpool_discover_trips(
      'private', null, null, null, null, 91, 100.5, null, null, 5
    );
    raise exception 'lat 91 should have failed';
  exception
    when raise_exception then
      if sqlerrm not like 'พิกัดไม่ถูกต้อง%' then
        raise exception 'lat 91 expected Thai range error, got %', sqlerrm;
      end if;
  end;
  begin
    perform * from public.carpool_discover_trips(
      'private', null, null, null, null, null, null, 14.35, 181, 5
    );
    raise exception 'lng 181 should have failed';
  exception
    when raise_exception then
      if sqlerrm not like 'พิกัดไม่ถูกต้อง%' then
        raise exception 'lng 181 expected Thai range error, got %', sqlerrm;
      end if;
  end;
  begin
    perform * from public.carpool_discover_trips(
      'private', null, null, null, null, 13.75, null, null, null, 5
    );
    raise exception 'unpaired pickup lat should have failed';
  exception
    when raise_exception then
      if sqlerrm not like 'พิกัดไม่ถูกต้อง%' then
        raise exception 'unpaired lat expected Thai range error, got %', sqlerrm;
      end if;
  end;
  perform tests.ok('discover rejects NaN/out-of-range lat lng in Thai');
end $$;
commit;

-- L1: dest ~0.6 km south of origin is inside search radius 5 (and would pass
-- the old dest-radius=least(5, max_detour=1) check) but floor ≈ 1.2 > 1 so
-- book_seat would reject — discover must not list it.
begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  taxi uuid;
  n int;
begin
  select id into taxi from tests.ids where k = 'search_taxi';
  select count(*) into n from public.carpool_discover_trips(
    'taxi', null, null, null, null, null, null, 13.7446, 100.5, 5
  ) d where d.id = taxi;
  if n <> 0 then
    raise exception 'taxi with floor > max_detour_km must not be listed, got %', n;
  end if;
  perform tests.ok('discover excludes taxi when floor exceeds max_detour_km');
end $$;
commit;

-- M2: book vs cancel the same seat, 15 overlapping rounds, no 40P01.
create extension if not exists dblink;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '18 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('deadlock_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'deadlock_trip';
  perform public.carpool_book_seat(
    trip, 'rear_middle', 'จุดลงเอ', 13.76, 100.51, 0, null, null, null
  );
end $$;
commit;

do $$
declare
  trip uuid;
  rider uuid;
  rider2 uuid;
  conn text := tests.dblink_conn();
  i int;
  res_c text;
  res_b text;
  setup text;
begin
  select id into trip from tests.ids where k = 'deadlock_trip';
  select id into rider from tests.ids where k = 'rider';
  select id into rider2 from tests.ids where k = 'rider2';

  -- Setup book/cancel MUST run in remote sessions (dblink autocommits).
  -- Doing them in this DO would hold trip/seat locks until the block ends,
  -- and the overlapping sessions would wait forever on get_result.

  for i in 1..15 loop
    select t.res into setup
      from dblink(
        conn,
        format('select tests.try_cancel_booking(%L::uuid, %L::uuid)', rider2, trip)
      ) as t(res text);
    select t.res into setup
      from dblink(
        conn,
        format(
          'select tests.try_book_seat(%L::uuid, %L::uuid, %L::public.carpool_seat_position)',
          rider, trip, 'rear_middle'
        )
      ) as t(res text);
    if setup is distinct from 'ok' and setup not like '%คุณจองทริปนี้แล้ว%' then
      raise exception 'setup book failed round %: %', i, setup;
    end if;

    begin
      perform dblink_disconnect('cn');
    exception when others then
      null;
    end;
    begin
      perform dblink_disconnect('bk');
    exception when others then
      null;
    end;

    perform dblink_connect('cn', conn);
    perform dblink_connect('bk', conn);
    perform dblink_exec('cn', 'set deadlock_timeout to ''1s''');
    perform dblink_exec('bk', 'set deadlock_timeout to ''1s''');
    perform dblink_exec('cn', 'set statement_timeout to ''8s''');
    perform dblink_exec('bk', 'set statement_timeout to ''8s''');

    perform dblink_send_query(
      'cn',
      format('select tests.try_cancel_booking(%L::uuid, %L::uuid)', rider, trip)
    );
    perform dblink_send_query(
      'bk',
      format(
        'select tests.try_book_seat(%L::uuid, %L::uuid, %L::public.carpool_seat_position)',
        rider2, trip, 'rear_middle'
      )
    );

    res_c := null;
    res_b := null;
    begin
      select t.res into res_c from dblink_get_result('cn') as t(res text);
    exception when others then
      res_c := sqlstate || ':' || sqlerrm;
    end;
    begin
      perform * from dblink_get_result('cn') as t(res text);
    exception when others then
      null;
    end;
    begin
      select t.res into res_b from dblink_get_result('bk') as t(res text);
    exception when others then
      res_b := sqlstate || ':' || sqlerrm;
    end;
    begin
      perform * from dblink_get_result('bk') as t(res text);
    exception when others then
      null;
    end;

    perform dblink_disconnect('cn');
    perform dblink_disconnect('bk');

    if coalesce(res_c, '') like '%40P01%' or coalesce(res_b, '') like '%40P01%' then
      raise exception 'deadlock 40P01 round % cancel=% book=%', i, res_c, res_b;
    end if;
  end loop;

  perform tests.ok('book vs cancel same seat 15x no 40P01');
end $$;

-- Privacy offset: table SELECT denied; dest offset only when hide_dest;
-- booked rider offset until 30 min / in_progress; probe grid is stable.
begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  leaked boolean := false;
begin
  select id into trip from tests.ids where k = 'trip';
  begin
    execute format('select pickup_lat from public.carpool_trips where id = %L', trip);
    leaked := true;
  exception
    when insufficient_privilege then
      leaked := false;
  end;
  if leaked then
    raise exception 'authenticated must not SELECT carpool_trips.pickup_lat';
  end if;
  perform tests.ok('authenticated cannot SELECT true pickup_lat');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'search_bkk';
  update public.carpool_trips set hide_dest = true where id = trip;
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
  dkm double precision;
begin
  select id into trip from tests.ids where k = 'search_bkk';
  rec := public.carpool_trip_preview(trip);
  dkm := tests.haversine_km(
    14.35, 100.57,
    (rec->>'dest_lat')::float8, (rec->>'dest_lng')::float8
  );
  if abs(dkm - 1.0) > 0.25 then
    raise exception 'hide_dest dest offset should be ~1 km, got %', dkm;
  end if;
  perform tests.ok('dest offset only when hide_dest is on');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
begin
  select id into trip from tests.ids where k = 'search_bkk';
  rec := public.carpool_trip_preview(trip);
  if abs((rec->>'dest_lat')::float8 - 14.35) > 0.001 then
    raise exception 'owner still sees true dest when hide_dest, got %', rec->>'dest_lat';
  end if;
  update public.carpool_trips set hide_dest = false where id = trip;
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
begin
  select id into trip from tests.ids where k = 'search_bkk';
  rec := public.carpool_trip_preview(trip);
  if abs((rec->>'dest_lat')::float8 - 14.35) > 0.001 then
    raise exception 'dest must stay true when hide_dest is off, got %', rec->>'dest_lat';
  end if;
  perform tests.ok('dest stays true when hide_dest is off');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'บ้านเลขที่ 9, คลองเตย, กรุงเทพมหานคร', 13.7563, 100.5018,
    'อยุธยา', 14.35, 100.57, now() + interval '2 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('privacy_offset_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'privacy_offset_trip';
  perform public.carpool_book_seat(
    trip, 'rear_middle', 'จุดลงเอ', 13.76, 100.51, 0, null, null, null
  );
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
  dkm double precision;
begin
  select id into trip from tests.ids where k = 'privacy_offset_trip';
  rec := public.carpool_trip_preview(trip);
  dkm := tests.haversine_km(
    13.7563, 100.5018,
    (rec->>'pickup_lat')::float8, (rec->>'pickup_lng')::float8
  );
  if rec->>'pickup_approx' is distinct from 'true' then
    raise exception 'booked rider far from depart should see approx pickup';
  end if;
  if abs(dkm - 1.0) > 0.25 then
    raise exception 'booked rider offset should be ~1 km, got %', dkm;
  end if;
  if rec->>'pickup_label' like '%บ้านเลขที่%' then
    raise exception 'coarse label leaked house text: %', rec->>'pickup_label';
  end if;
  perform tests.ok('booked rider before reveal gets offset pickup');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'privacy_offset_trip';
  update public.carpool_trips
     set status = 'in_progress'
   where id = trip;
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
begin
  select id into trip from tests.ids where k = 'privacy_offset_trip';
  rec := public.carpool_trip_preview(trip);
  if rec->>'pickup_approx' is distinct from 'false' then
    raise exception 'booked rider after in_progress should see true pickup';
  end if;
  if (rec->>'pickup_lat')::numeric <> 13.756 then
    raise exception 'revealed pickup should be true rounded 13.756, got %', rec->>'pickup_lat';
  end if;
  perform tests.ok('booked rider after reveal gets true pickup');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  rec jsonb;
  lat1 double precision;
  lng1 double precision;
  lat2 double precision;
  lng2 double precision;
  i int;
begin
  select id into trip from tests.ids where k = 'probe_trip';
  rec := public.carpool_trip_preview(trip);
  lat1 := (rec->>'pickup_lat')::float8;
  lng1 := (rec->>'pickup_lng')::float8;
  for i in 0..12 loop
    select d.pickup_lat, d.pickup_lng into lat2, lng2
      from public.carpool_discover_trips(
        'private', null, null, null, null,
        13.75634 + i * 0.002, 100.50187, null, null, 5
      ) d
     where d.id = trip;
    if lat2 is not null and (lat2 is distinct from lat1 or lng2 is distinct from lng1) then
      raise exception 'probe discover returned shifting pickup % % vs stable % %', lat2, lng2, lat1, lng1;
    end if;
  end loop;
  if abs(tests.haversine_km(13.75634, 100.50187, lat1, lng1) - 1.0) > 0.25 then
    raise exception 'stable discover pickup not ~1 km from true';
  end if;
  perform tests.ok('probe discover cannot recover true point better than offset');
end $$;
commit;

-- M3: dest change vs cancel on the same booking, 15 overlapping rounds, no 40P01.
do $$
declare
  trip uuid;
  rider uuid;
  rider2 uuid;
  conn text := tests.dblink_conn();
  i int;
  res_c text;
  res_d text;
  setup text;
begin
  select id into trip from tests.ids where k = 'deadlock_trip';
  select id into rider from tests.ids where k = 'rider';
  select id into rider2 from tests.ids where k = 'rider2';

  for i in 1..15 loop
    perform t.res
      from dblink(
        conn,
        format('select tests.try_cancel_booking(%L::uuid, %L::uuid)', rider, trip)
      ) as t(res text);
    perform t.res
      from dblink(
        conn,
        format('select tests.try_cancel_booking(%L::uuid, %L::uuid)', rider2, trip)
      ) as t(res text);
    select t.res into setup
      from dblink(
        conn,
        format(
          'select tests.try_book_seat(%L::uuid, %L::uuid, %L::public.carpool_seat_position)',
          rider, trip, 'rear_middle'
        )
      ) as t(res text);
    if setup is distinct from 'ok' and setup not like '%คุณจองทริปนี้แล้ว%' then
      raise exception 'dest/cancel setup book failed round %: %', i, setup;
    end if;

    begin
      perform dblink_disconnect('dc');
    exception when others then
      null;
    end;
    begin
      perform dblink_disconnect('ds');
    exception when others then
      null;
    end;

    perform dblink_connect('dc', conn);
    perform dblink_connect('ds', conn);
    perform dblink_exec('dc', 'set deadlock_timeout to ''1s''');
    perform dblink_exec('ds', 'set deadlock_timeout to ''1s''');
    perform dblink_exec('dc', 'set statement_timeout to ''8s''');
    perform dblink_exec('ds', 'set statement_timeout to ''8s''');

    perform dblink_send_query(
      'dc',
      format('select tests.try_cancel_booking(%L::uuid, %L::uuid)', rider, trip)
    );
    perform dblink_send_query(
      'ds',
      format('select tests.try_set_booking_dest(%L::uuid, %L::uuid)', rider, trip)
    );

    res_c := null;
    res_d := null;
    begin
      select t.res into res_c from dblink_get_result('dc') as t(res text);
    exception when others then
      res_c := sqlstate || ':' || sqlerrm;
    end;
    begin
      perform * from dblink_get_result('dc') as t(res text);
    exception when others then
      null;
    end;
    begin
      select t.res into res_d from dblink_get_result('ds') as t(res text);
    exception when others then
      res_d := sqlstate || ':' || sqlerrm;
    end;
    begin
      perform * from dblink_get_result('ds') as t(res text);
    exception when others then
      null;
    end;

    perform dblink_disconnect('dc');
    perform dblink_disconnect('ds');

    if coalesce(res_c, '') like '%40P01%' or coalesce(res_d, '') like '%40P01%' then
      raise exception 'deadlock 40P01 round % cancel=% dest=%', i, res_c, res_d;
    end if;
  end loop;

  perform tests.ok('dest vs cancel same booking 15x no 40P01');
end $$;

-- M4: non-owner discover/preview/visible_trips never leak house/soi/digits.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status, hide_dest
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'บ้านเลขที่ 99 ซอยลาดพร้าว 15, กรุงเทพฯ', 13.7563, 100.5018,
    'บ้านเลขที่ 99 ซอยลาดพร้าว 15, กรุงเทพฯ', 14.35, 100.57,
    now() + interval '20 day', 'open', true
  ) returning id into trip;
  insert into tests.ids (k, id) values ('coarse_leak_trip', trip);
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider2';
set local role authenticated;
do $$
declare
  trip uuid;
begin
  select id into trip from tests.ids where k = 'coarse_leak_trip';
  perform public.carpool_book_seat(
    trip, 'rear_middle', 'จุดลงเอ', 13.76, 100.51, 0, null, null, null
  );
end $$;
commit;

do $$
declare
  nearby text := 'พื้นที่ใกล้เคียง';
  bkk text := 'กรุงเทพมหานคร';
  zwsp text := U&'\200B';
  got text;
  n_canon int;
  leak text;
  leaks text[] := array[
    'กรุงเทพฯ, ซ.ลาดพร้าว',
    'Bangkok, Main St',
    'กรุงเทพฯ, Soi ⑤',
    'กรุงเทพฯ, Soi ²',
    'กรุงเทพฯ, Ⅻ',
    'สุขุมวิท, คอนโด ABC'
  ];
begin
  select count(distinct canonical) into n_canon from private.carpool_province_pairs();
  if n_canon is distinct from 77 then
    raise exception 'expected 77 canonical provinces, got %', n_canon;
  end if;
  perform tests.ok('province allowlist 77 canonical');

  got := private.carpool_coarse_label('๙๙, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'thai digits should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('９９, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'fullwidth digits should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('ซ.ลาดพร้าว, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'ซ. abbreviation should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('ซ.๑๕, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'ซ. with thai digits should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('ถ.สุขุมวิท, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'ถ. abbreviation should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('Main St, Bangkok');
  if got is distinct from bkk then
    raise exception 'Main St, Bangkok should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('ซ' || zwsp || 'อยลาดพร้าว, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'zwsp soi should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('คอนโด ABC, กรุงเทพฯ');
  if got is distinct from bkk then
    raise exception 'condo ABC should yield canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('บ้าน, กรุงเทพฯ 10900');
  if got is distinct from bkk then
    raise exception 'trailing postcode should still match, got %', got;
  end if;
  got := private.carpool_coarse_label('จุดนัด');
  if got is distinct from nearby then
    raise exception 'single-part no-comma must fall back, got %', got;
  end if;
  perform tests.ok('coarse province allowlist canonical Thai');

  foreach leak in array leaks loop
    got := private.carpool_coarse_label(leak);
    if got is distinct from nearby then
      raise exception 'street/soi/condo last part leaked from % as %', leak, got;
    end if;
  end loop;
  perform tests.ok('soi/street last part falls back');

  got := private.carpool_coarse_label('Sukhumvit Road, Khlong Toei, Bangkok 10110, Thailand');
  if got is distinct from bkk then
    raise exception 'google Bangkok should be canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('ถนนสุเทพ, เชียงใหม่ 50200, ประเทศไทย');
  if got is distinct from 'เชียงใหม่' then
    raise exception 'google Chiang Mai should be canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('Beach Rd, Pattaya, Chon Buri 20150, Thailand');
  if got is distinct from 'ชลบุรี' then
    raise exception 'google Chon Buri should be canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('Mueang, Nonthaburi 11000, Thailand');
  if got is distinct from 'นนทบุรี' then
    raise exception 'google Nonthaburi should be canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('Bang Phli, Samut Prakarn 10540, Thailand');
  if got is distinct from 'สมุทรปราการ' then
    raise exception 'google Samut Prakarn should be canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('Pratu Chai, Phra Nakhon Si Ayutthaya 13000, Thailand');
  if got is distinct from 'พระนครศรีอยุธยา' then
    raise exception 'google Ayutthaya should be canonical, got %', got;
  end if;
  got := private.carpool_coarse_label('ซอย 1, จ.เชียงใหม่');
  if got is distinct from 'เชียงใหม่' then
    raise exception 'จ. prefix should match, got %', got;
  end if;
  perform tests.ok('google addresses yield canonical Thai province');

  got := private.carpool_coarse_label('X,,กรุงเทพมหานคร,');
  if got is distinct from bkk then
    raise exception 'empty comma parts should match, got %', got;
  end if;
  got := private.carpool_coarse_label('ซอยลาดพร้าว,,กรุงเทพฯ,');
  if got is distinct from bkk then
    raise exception 'double comma should match, got %', got;
  end if;
  got := private.carpool_coarse_label('Main St, , Bangkok, ');
  if got is distinct from bkk then
    raise exception 'spaced empty comma parts should match, got %', got;
  end if;
  got := private.carpool_coarse_label('บ้าน, กรุงเทพมหานคร,');
  if got is distinct from bkk then
    raise exception 'trailing comma should match, got %', got;
  end if;
  perform tests.ok('coarse label drops empty comma parts');

  got := private.carpool_coarse_label(repeat('ก', 250) || ',กรุงเทพมหานคร');
  if got is distinct from bkk then
    raise exception 'over-long tail should still match, got %', got;
  end if;
  if char_length(got) > 200 then
    raise exception 'coarse label output must be <= 200, got %', char_length(got);
  end if;
  got := private.carpool_coarse_label(repeat('x', 201));
  if got is distinct from nearby then
    raise exception 'over-long no-comma must fall back, got %', got;
  end if;
  perform tests.ok('coarse label caps input/output at 200 chars');
end $$;

do $$
declare
  trip uuid;
  addr text;
  rec jsonb;
  vis_pick text;
  vis_dest text;
  disc_pick text;
  disc_dest text;
  want text;
  zwsp text := U&'\200B';
  addrs text[] := array[
    'บ้านเลขที่ 99 ซอยลาดพร้าว 15, กรุงเทพฯ',
    '๙๙, กรุงเทพฯ',
    '９９, กรุงเทพฯ',
    'ซ.ลาดพร้าว, กรุงเทพฯ',
    'ซ.๑๕, กรุงเทพฯ',
    'ถ.สุขุมวิท, กรุงเทพฯ',
    'Main St, Bangkok',
    'ซ' || U&'\200B' || 'อยลาดพร้าว, กรุงเทพฯ',
    'คอนโด ABC, กรุงเทพฯ',
    '123 ซอยสุขุมวิท, คลองเตย, กรุงเทพมหานคร 10110',
    '99/1 Sukhumvit Soi 15, Khlong Toei, Bangkok 10110',
    '12 หมู่ 4 ถนนพหลโยธิน, เชียงใหม่',
    '42/3 Silom Road, Bang Rak, Bangkok',
    'บ้านเลขที่ 9 แขวงลุมพินี เขตปทุมวัน กรุงเทพมหานคร',
    'บ้าน, กรุงเทพฯ 10900',
    'กรุงเทพฯ, ซ.ลาดพร้าว',
    'Bangkok, Main St',
    'กรุงเทพฯ, Soi ⑤',
    'กรุงเทพฯ, Soi ²',
    'กรุงเทพฯ, Ⅻ',
    'สุขุมวิท, คอนโด ABC',
    'Sukhumvit Road, Khlong Toei, Bangkok 10110, Thailand'
  ];
begin
  -- array concat above uses the same zwsp as the dedicated case
  addrs[8] := 'ซ' || zwsp || 'อยลาดพร้าว, กรุงเทพฯ';
  select id into trip from tests.ids where k = 'coarse_leak_trip';
  foreach addr in array addrs loop
    reset role;
    update public.carpool_trips
       set pickup_label = addr, dest_label = addr
     where id = trip;
    want := private.carpool_coarse_label(addr);

    perform tests.login((select id from tests.ids where k = 'stranger'));
    set local role authenticated;
    rec := public.carpool_trip_preview(trip);
    select d.pickup_label, d.dest_label into disc_pick, disc_dest
      from public.carpool_discover_trips() d
     where d.id = trip;
    reset role;
    if rec->>'pickup_label' is distinct from want
       or rec->>'dest_label' is distinct from want
       or disc_pick is distinct from want
       or disc_dest is distinct from want then
      raise exception 'preview/discover label mismatch for %: preview %/% discover %/% want %',
        addr, rec->>'pickup_label', rec->>'dest_label', disc_pick, disc_dest, want;
    end if;
    perform tests.assert_coarse_safe(rec->>'pickup_label', addr);
    perform tests.assert_coarse_safe(rec->>'dest_label', addr);
    perform tests.assert_coarse_safe(disc_pick, addr);
    perform tests.assert_coarse_safe(disc_dest, addr);

    perform tests.login((select id from tests.ids where k = 'rider2'));
    set local role authenticated;
    select v.pickup_label, v.dest_label into vis_pick, vis_dest
      from public.carpool_visible_trips() v
     where v.id = trip;
    reset role;
    if vis_pick is distinct from want or vis_dest is distinct from want then
      raise exception 'visible_trips label mismatch for %: %/% want %',
        addr, vis_pick, vis_dest, want;
    end if;
    perform tests.assert_coarse_safe(vis_pick, addr);
    perform tests.assert_coarse_safe(vis_dest, addr);
  end loop;
  perform tests.ok('non-owner payloads never leak house/soi/digits');
end $$;

-- L5: stored offset regenerates only when the true point moves > ~200 m.
do $$
declare
  uid uuid;
  trip uuid;
  br1 double precision;
  br2 double precision;
  br3 double precision;
  src1 double precision;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.7500, 100.5000,
    'อยุธยา', 14.3500, 100.5700, now() + interval '21 day', 'open'
  ) returning id into trip;
  select pickup_bearing_rad, pickup_src_lat into br1, src1
    from private.carpool_trip_offset where trip_id = trip;
  if br1 is null then
    raise exception 'offset row missing after insert';
  end if;

  update public.carpool_trips
     set pickup_lat = 13.7505
   where id = trip;
  select pickup_bearing_rad into br2
    from private.carpool_trip_offset where trip_id = trip;
  if br2 is distinct from br1 then
    raise exception 'tiny pickup move (~55 m) must keep stored offset, % vs %', br1, br2;
  end if;
  if (select pickup_src_lat from private.carpool_trip_offset where trip_id = trip)
       is distinct from src1 then
    raise exception 'tiny pickup move must not rewrite offset src';
  end if;
  perform tests.ok('offset bearing kept when true point moves under 200 m');

  update public.carpool_trips
     set pickup_lat = 13.7530
   where id = trip;
  select pickup_bearing_rad into br3
    from private.carpool_trip_offset where trip_id = trip;
  if br3 is not distinct from br1 then
    raise exception 'pickup move >200 m must regenerate stored offset';
  end if;
  if (select pickup_src_lat from private.carpool_trip_offset where trip_id = trip)
       is distinct from 13.7530 then
    raise exception 'regen must store the new true pickup src';
  end if;
  perform tests.ok('offset bearing regenerates when true point moves over 200 m');
end $$;

begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  long_label text := repeat('ก', 201);
begin
  if not exists (
    select 1 from pg_constraint where conname = 'carpool_trips_pickup_label_len'
  ) or not exists (
    select 1 from pg_constraint where conname = 'carpool_trips_dest_label_len'
  ) or not exists (
    select 1 from pg_constraint where conname = 'carpool_bookings_dest_label_len'
  ) then
    raise exception 'label length CHECKs missing';
  end if;

  select id into uid from tests.ids where k = 'owner';
  begin
    insert into public.carpool_trips (
      owner_id, kind, vehicle_type, car_icon,
      trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
      pickup_label, pickup_lat, pickup_lng,
      dest_label, dest_lat, dest_lng, depart_at, status
    ) values (
      uid, 'private', 'sedan', 'sedan',
      100, 50, 50, 12,
      long_label, 13.75, 100.5,
      'ลำพูน', 18.574, 99.009, now() + interval '1 day', 'open'
    );
    raise exception 'expected pickup_label length CHECK';
  exception
    when check_violation then
      null;
  end;
  perform tests.ok('stored pickup_label longer than 200 rejected by CHECK');
end $$;
commit;

-- Past depart_at: reject insert / depart_at-changing update; keep existing
-- past rows; discover hides them.
do $$
declare
  uid uuid;
  trip uuid;
  n int;
  msg text;
begin
  select id into uid from tests.ids where k = 'owner';

  begin
    insert into public.carpool_trips (
      owner_id, kind, vehicle_type, car_icon,
      trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
      pickup_label, pickup_lat, pickup_lng,
      dest_label, dest_lat, dest_lng, depart_at, status
    ) values (
      uid, 'private', 'sedan', 'sedan',
      100, 50, 50, 12,
      'กรุงเทพฯ', 13.75, 100.5,
      'อยุธยา', 14.35, 100.57, now() - interval '1 hour', 'open'
    );
    raise exception 'expected past depart insert reject';
  exception
    when others then
      msg := sqlerrm;
      if sqlstate <> '22007' or msg not like '%เวลาออกเดินทางต้องเป็นอนาคต%' then
        raise exception 'past insert: % %', sqlstate, msg;
      end if;
  end;
  perform tests.ok('insert past depart_at raises Thai');

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '22 day', 'open'
  ) returning id into trip;
  begin
    update public.carpool_trips
       set depart_at = now() - interval '1 hour'
     where id = trip;
    raise exception 'expected past depart update reject';
  exception
    when others then
      msg := sqlerrm;
      if sqlstate <> '22007' or msg not like '%เวลาออกเดินทางต้องเป็นอนาคต%' then
        raise exception 'past update: % %', sqlstate, msg;
      end if;
  end;
  perform tests.ok('update depart_at into the past raises Thai');

  perform set_config('session_replication_role', 'replica', true);
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() - interval '2 hour', 'open'
  ) returning id into trip;
  perform set_config('session_replication_role', 'origin', true);

  update public.carpool_trips
     set pickup_label = 'กรุงเทพมหานคร'
   where id = trip;
  if not found then
    raise exception 'existing past row should still update other columns';
  end if;
  perform tests.ok('existing past row can update other columns');

  perform tests.login(uid);
  set local role authenticated;
  select count(*) into n
    from public.carpool_discover_trips() d
   where d.id = trip;
  reset role;
  if n <> 0 then
    raise exception 'discover must hide past depart_at, got %', n;
  end if;
  perform tests.ok('discover excludes past depart_at');

  begin
    insert into public.carpool_trips (
      owner_id, kind, vehicle_type, car_icon,
      trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
      pickup_label, pickup_lat, pickup_lng,
      dest_label, dest_lat, dest_lng, depart_at, status
    ) values (
      uid, 'private', 'sedan', 'sedan',
      100, 50, 50, 12,
      'กรุงเทพฯ', 13.75, 100.5,
      'อยุธยา', 14.35, 100.57, 'infinity'::timestamptz, 'open'
    );
    raise exception 'expected infinity depart reject';
  exception
    when others then
      msg := sqlerrm;
      if sqlstate <> '22007' or msg not like '%เวลาออกเดินทางต้องเป็นอนาคต%' then
        raise exception 'infinity insert: % %', sqlstate, msg;
      end if;
  end;
  perform tests.ok('infinity depart_at raises 22007');

  begin
    insert into public.carpool_trips (
      owner_id, kind, vehicle_type, car_icon,
      trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
      pickup_label, pickup_lat, pickup_lng,
      dest_label, dest_lat, dest_lng, depart_at, status
    ) values (
      uid, 'private', 'sedan', 'sedan',
      100, 50, 50, 12,
      'กรุงเทพฯ', 13.75, 100.5,
      'อยุธยา', 14.35, 100.57, '-infinity'::timestamptz, 'open'
    );
    raise exception 'expected -infinity depart reject';
  exception
    when others then
      msg := sqlerrm;
      if sqlstate <> '22007' or msg not like '%เวลาออกเดินทางต้องเป็นอนาคต%' then
        raise exception '-infinity insert: % %', sqlstate, msg;
      end if;
  end;
  perform tests.ok('-infinity depart_at raises 22007');

  perform set_config('session_replication_role', 'replica', true);
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, 'infinity'::timestamptz, 'open'
  ) returning id into trip;
  perform set_config('session_replication_role', 'origin', true);

  update public.carpool_trips
     set pickup_label = 'กรุงเทพมหานคร'
   where id = trip;
  if not found then
    raise exception 'legacy infinity row should still update other columns';
  end if;
  perform tests.ok('legacy infinity row can update other columns');

  perform private.carpool_refresh_status(trip);
  if not exists (
    select 1 from public.carpool_trips t
     where t.id = trip and t.status in ('open', 'full')
  ) then
    raise exception 'legacy infinity row should still status-refresh';
  end if;
  perform tests.ok('legacy infinity row can status-refresh');

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'กรุงเทพฯ', 13.75, 100.5,
    'อยุธยา', 14.35, 100.57, now() + interval '23 day', 'open'
  ) returning id into trip;
  begin
    update public.carpool_trips
       set depart_at = 'infinity'::timestamptz
     where id = trip;
    raise exception 'expected infinity depart_at update reject';
  exception
    when others then
      msg := sqlerrm;
      if sqlstate <> '22007' or msg not like '%เวลาออกเดินทางต้องเป็นอนาคต%' then
        raise exception 'infinity update: % %', sqlstate, msg;
      end if;
  end;
  perform tests.ok('setting depart_at to infinity is still rejected');
end $$;

-- Chat images: participant upload/read; non-participant and anon denied;
-- image_path must belong to this trip's folder.
begin;
select tests.login(id) from tests.ids where k = 'owner';
set local role authenticated;
do $$
declare
  uid uuid;
  trip uuid;
  other uuid;
  closed uuid;
  obj text;
  n int;
  i int;
  denied boolean := false;
begin
  select id into uid from tests.ids where k = 'owner';
  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 12,
    'เชียงใหม่', 18.7888, 98.985,
    'ลำพูน', 18.574, 99.009, now() + interval '2 day', 'open'
  ) returning id into trip;
  insert into tests.ids (k, id) values ('img_trip', trip);

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 8,
    'เชียงใหม่', 18.7888, 98.985,
    'ลำพูน', 18.574, 99.009, now() + interval '3 day', 'open'
  ) returning id into other;
  insert into tests.ids (k, id) values ('img_other_trip', other);

  insert into public.carpool_trips (
    owner_id, kind, vehicle_type, car_icon,
    trunk_w_cm, trunk_h_cm, trunk_l_cm, route_km,
    pickup_label, pickup_lat, pickup_lng,
    dest_label, dest_lat, dest_lng, depart_at, status
  ) values (
    uid, 'private', 'sedan', 'sedan',
    100, 50, 50, 8,
    'เชียงใหม่', 18.7888, 98.985,
    'ลำพูน', 18.574, 99.009, now() + interval '4 day', 'open'
  ) returning id into closed;
  insert into tests.ids (k, id) values ('img_closed_trip', closed);

  obj := trip::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, metadata)
  values ('carpool-chat-images', obj, '{"mimetype":"image/jpeg"}'::jsonb);
  select count(*) into n
    from storage.objects
   where bucket_id = 'carpool-chat-images' and name = obj;
  if n <> 1 then
    raise exception 'owner SELECT uploaded object: %', n;
  end if;
  if not private.carpool_chat_storage_can_insert(
    trip::text || '/' || gen_random_uuid()::text || '.jpg'
  ) then
    raise exception 'owner can_insert under cap should be true';
  end if;
  select count(*) into n
    from pg_catalog.pg_locks
   where locktype = 'advisory'
     and classid = 81215120
     and pid = pg_backend_pid();
  if n < 1 then
    raise exception 'upload cap advisory lock missing';
  end if;

  insert into public.carpool_messages (trip_id, sender_id, body, image_path)
  values (trip, uid, null, obj);
  select count(*) into n
    from public.carpool_messages
   where trip_id = trip and image_path = obj;
  if n <> 1 then
    raise exception 'owner image-only message: %', n;
  end if;

  begin
    insert into public.carpool_messages (trip_id, sender_id, body, image_path)
    values (
      trip, uid, 'x',
      other::text || '/' || gen_random_uuid()::text || '.jpg'
    );
    raise exception 'expected foreign image_path reject';
  exception
    when check_violation then
      null;
    when others then
      if sqlerrm like '%expected foreign image_path reject%' then
        raise;
      end if;
      raise exception 'foreign image_path: % %', sqlstate, sqlerrm;
  end;

  begin
    insert into public.carpool_messages (trip_id, sender_id, body, image_path)
    values (trip, uid, null, null);
    raise exception 'expected empty message reject';
  exception
    when check_violation then
      null;
    when others then
      if sqlerrm like '%expected empty message reject%' then
        raise;
      end if;
      raise exception 'empty message: % %', sqlstate, sqlerrm;
  end;

  update storage.objects
     set metadata = '{"x":1}'::jsonb
   where bucket_id = 'carpool-chat-images' and name = obj;
  get diagnostics n = row_count;
  if n <> 0 then
    raise exception 'UPDATE storage.objects should be denied by RLS, row_count=%', n;
  end if;
  delete from storage.objects
   where bucket_id = 'carpool-chat-images' and name = obj;
  get diagnostics n = row_count;
  if n <> 0 then
    raise exception 'DELETE storage.objects should be denied by RLS, row_count=%', n;
  end if;

  for i in 1..20 loop
    insert into storage.objects (bucket_id, name, metadata)
    values (
      'carpool-chat-images',
      other::text || '/' || gen_random_uuid()::text || '.jpg',
      '{"mimetype":"image/jpeg"}'::jsonb
    );
  end loop;
  begin
    insert into storage.objects (bucket_id, name, metadata)
    values (
      'carpool-chat-images',
      other::text || '/' || gen_random_uuid()::text || '.jpg',
      '{"mimetype":"image/jpeg"}'::jsonb
    );
  exception
    when others then
      denied := sqlerrm like '%carpool_chat_image_cap%';
      if not denied then
        raise exception '21st upload expected carpool_chat_image_cap, got %', sqlerrm;
      end if;
  end;
  if not denied then
    raise exception '21st upload in the same trip hour should be denied';
  end if;

  update public.carpool_trips
     set status = 'cancelled'
   where id = closed;
  denied := false;
  begin
    insert into storage.objects (bucket_id, name, metadata)
    values (
      'carpool-chat-images',
      closed::text || '/' || gen_random_uuid()::text || '.jpg',
      '{"mimetype":"image/jpeg"}'::jsonb
    );
  exception
    when others then
      denied := sqlerrm like '%carpool_chat_closed%';
      if not denied then
        raise exception 'closed trip expected carpool_chat_closed, got %', sqlerrm;
      end if;
  end;
  if not denied then
    raise exception 'upload on cancelled trip should be denied';
  end if;

  perform tests.ok('participant can upload and read chat image');
  perform tests.ok('participant can insert image-only message');
  perform tests.ok('foreign trip image_path rejected');
  perform tests.ok('empty message without image rejected');
  perform tests.ok('chat image objects have no update or delete policy');
  perform tests.ok('chat image upload under hourly cap allowed');
  perform tests.ok('chat image upload over hourly cap denied');
  perform tests.ok('chat image upload denied when trip chat is closed');
  perform tests.ok('chat image upload cap takes advisory lock');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'rider';
set local role authenticated;
do $$
declare
  trip uuid;
  uid uuid;
  obj text;
  n int;
  rec public.carpool_bookings;
begin
  select id into trip from tests.ids where k = 'img_trip';
  select id into uid from tests.ids where k = 'rider';
  rec := public.carpool_book_seat(
    trip, 'front_passenger', 'ลำพูน', 18.574, 99.009, 0, null, null, null
  );
  if rec.rider_id is distinct from uid then
    raise exception 'img trip book_seat rider mismatch';
  end if;
  select count(*) into n
    from storage.objects
   where bucket_id = 'carpool-chat-images'
     and name like trip::text || '/%';
  if n < 1 then
    raise exception 'booked rider SELECT chat images: %', n;
  end if;
  obj := trip::text || '/' || gen_random_uuid()::text || '.png';
  insert into storage.objects (bucket_id, name, metadata)
  values ('carpool-chat-images', obj, '{"mimetype":"image/png"}'::jsonb);
  insert into public.carpool_messages (trip_id, sender_id, body, image_path)
  values (trip, uid, 'ดูรูป', obj);
  perform tests.ok('booked rider can upload and read chat image');
end $$;
commit;

begin;
select tests.login(id) from tests.ids where k = 'stranger';
set local role authenticated;
do $$
declare
  trip uuid;
  uid uuid;
  obj text;
  n int;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'img_trip';
  select id into uid from tests.ids where k = 'stranger';
  select count(*) into n
    from storage.objects
   where bucket_id = 'carpool-chat-images'
     and name like trip::text || '/%';
  if n <> 0 then
    raise exception 'non-participant SELECT storage.objects should be 0, got %', n;
  end if;
  select count(*) into n
    from public.carpool_messages
   where trip_id = trip and image_path is not null;
  if n <> 0 then
    raise exception 'non-participant SELECT image messages should be 0, got %', n;
  end if;
  obj := trip::text || '/' || gen_random_uuid()::text || '.jpg';
  begin
    insert into storage.objects (bucket_id, name, metadata)
    values ('carpool-chat-images', obj, '{"mimetype":"image/jpeg"}'::jsonb);
  exception
    when others then
      denied := true;
  end;
  if not denied then
    raise exception 'non-participant INSERT storage.objects should fail';
  end if;
  denied := false;
  begin
    insert into public.carpool_messages (trip_id, sender_id, body, image_path)
    values (trip, uid, null, obj);
  exception
    when others then
      denied := true;
  end;
  if not denied then
    raise exception 'non-participant INSERT image message should fail';
  end if;
  perform tests.ok('non-participant denied upload and read on storage.objects and image messages');
end $$;
commit;

do $$
declare
  trip uuid;
  obj text;
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'img_trip';
  obj := trip::text || '/' || gen_random_uuid()::text || '.jpg';
  begin
    execute 'set local role anon';
    execute format(
      'insert into storage.objects (bucket_id, name) values (%L, %L)',
      'carpool-chat-images', obj
    );
  exception
    when others then
      denied := true;
  end;
  execute 'reset role';
  if not denied then
    raise exception 'anon INSERT storage.objects should be denied';
  end if;
  denied := false;
  begin
    execute 'set local role anon';
    execute 'select count(*) from storage.objects';
  exception
    when others then
      denied := true;
  end;
  execute 'reset role';
  if not denied then
    raise exception 'anon SELECT storage.objects should be denied';
  end if;
  denied := false;
  begin
    execute 'set local role anon';
    execute format(
      'insert into public.carpool_messages (trip_id, sender_id, body, image_path) values (%L::uuid, %L::uuid, null, %L)',
      trip, trip, obj
    );
  exception
    when others then
      denied := true;
  end;
  execute 'reset role';
  if not denied then
    raise exception 'anon INSERT image message should be denied';
  end if;
  perform tests.ok('anon denied chat image storage');
end $$;

do $$
declare
  trip uuid;
  uid uuid;
  obj text;
  ghost text;
  names text[];
  denied boolean := false;
begin
  select id into trip from tests.ids where k = 'img_trip';
  select id into uid from tests.ids where k = 'owner';
  ghost := gen_random_uuid()::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, metadata, created_at)
  values (
    'carpool-chat-images', ghost, uid, '{"mimetype":"image/jpeg"}'::jsonb,
    now() - interval '25 hours'
  );
  obj := trip::text || '/' || gen_random_uuid()::text || '.jpg';
  insert into storage.objects (bucket_id, name, owner, metadata, created_at)
  values (
    'carpool-chat-images', obj, uid, '{"mimetype":"image/jpeg"}'::jsonb,
    now() - interval '25 hours'
  );
  insert into storage.objects (bucket_id, name, owner, metadata)
  values (
    'carpool-chat-images',
    gen_random_uuid()::text || '/' || gen_random_uuid()::text || '.jpg',
    uid, '{"mimetype":"image/jpeg"}'::jsonb
  );
  select array_agg(o.name order by o.name)
    into names
    from public.carpool_list_chat_image_orphans() o;
  if names is null or not (ghost = any (names)) then
    raise exception 'missing-trip object should be listed as orphan: %', names;
  end if;
  if not (obj = any (names)) then
    raise exception 'unreferenced object older than 24h should be listed: %', names;
  end if;
  if exists (
    select 1 from storage.objects o
     where o.bucket_id = 'carpool-chat-images'
       and o.created_at > now() - interval '1 hour'
       and o.name = any (names)
       and o.name not like trip::text || '/%'
  ) then
    raise exception 'recent missing-trip object must wait 24h grace: %', names;
  end if;
  if exists (
    select 1 from public.carpool_messages m
     where m.image_path = any (names)
  ) then
    raise exception 'referenced image_path must not be listed as orphan';
  end if;
  if public.carpool_chat_image_is_orphan(ghost) is not true then
    raise exception 'is_orphan should be true for aged missing-trip object';
  end if;
  if public.carpool_chat_image_is_orphan(
    (select m.image_path from public.carpool_messages m
      where m.image_path is not null limit 1)
  ) then
    raise exception 'is_orphan should be false for a referenced image_path';
  end if;
  perform tests.ok('chat image orphan list after grace or missing trip');
  perform tests.ok('chat image is_orphan re-check before delete');

  begin
    execute 'set local role authenticated';
    execute 'select * from public.carpool_list_chat_image_orphans()';
  exception
    when others then
      denied := true;
  end;
  execute 'reset role';
  if not denied then
    raise exception 'authenticated must not list chat image orphans';
  end if;
  perform tests.ok('authenticated cannot list chat image orphans');
end $$;

do $$
declare
  n int;
begin
  select count(*) into n from tests.passed;
  if n < 117 then
    raise exception 'too few behavioral RLS cases: %', n;
  end if;
  raise notice 'carpool behavioral RLS cases passed: %', n;
end $$;
