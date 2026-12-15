-- Reject past depart_at on insert / when depart_at changes, and hide past
-- trips from discover. NEW FILE after 20261125120000. Do not edit earlier
-- migrations. Do not apply this to any remote DB from CI.
-- CI applies it only to ephemeral Postgres (supabase/tests/run-carpool-rls.sh).
-- NOT applied to the live project.
--
-- Existing rows with a past depart_at stay as they are. Updates that do not
-- change depart_at still succeed. Insert of a past time, or an update that
-- sets depart_at to the past, raises Thai with SQLSTATE 22007.
-- Infinity / -infinity are rejected the same way, but only on INSERT or when
-- depart_at itself changes, so a legacy infinity row can still be labelled,
-- cancelled, or status-refreshed. Comparison is minute precision (aligned with
-- the create-trip datetime-local field).
--
-- INSERT ... ON CONFLICT DO NOTHING with a past/infinite depart_at still
-- raises: the BEFORE INSERT trigger fires before uniqueness is considered.
-- The app does not use ON CONFLICT on carpool_trips.
--
-- Trigger is INVOKER (NEW-row check only). search_path ''. No EXECUTE grant.
-- Discover stays SECURITY DEFINER. Add nothing to Realtime. No explicit BEGIN/COMMIT.

drop trigger if exists carpool_trips_depart_future on public.carpool_trips;
drop function if exists private.carpool_reject_past_depart();

create function private.carpool_reject_past_depart()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' or new.depart_at is distinct from old.depart_at then
    if new.depart_at = 'infinity'::timestamptz
       or new.depart_at = '-infinity'::timestamptz
       or pg_catalog.date_trunc('minute', new.depart_at)
          <= pg_catalog.date_trunc('minute', pg_catalog.now()) then
      raise exception 'เวลาออกเดินทางต้องเป็นอนาคต' using errcode = '22007';
    end if;
  end if;
  return new;
end;
$$;

comment on function private.carpool_reject_past_depart() is
  'Trigger (invoker): reject insert of past/infinite depart_at, or update that moves depart_at into the past. Existing past rows are left alone. SQLSTATE 22007.';

revoke all on function private.carpool_reject_past_depart() from public, anon, authenticated;

create trigger carpool_trips_depart_future
  before insert or update on public.carpool_trips
  for each row
  execute function private.carpool_reject_past_depart();

-- Same signature as 20261118150000. CREATE OR REPLACE keeps grants.
create or replace function public.carpool_discover_trips(
  p_kind public.carpool_trip_kind default null,
  p_origin_province_code text default null,
  p_dest_province_code text default null,
  p_origin_district_code text default null,
  p_dest_district_code text default null,
  p_pickup_lat double precision default null,
  p_pickup_lng double precision default null,
  p_dest_lat double precision default null,
  p_dest_lng double precision default null,
  p_radius_km numeric default null
)
returns table (
  id uuid,
  kind public.carpool_trip_kind,
  vehicle_type public.carpool_vehicle_type,
  car_icon text,
  route_km numeric,
  depart_at timestamptz,
  status public.carpool_trip_status,
  pickup_label text,
  dest_label text,
  pickup_lat double precision,
  pickup_lng double precision,
  dest_lat double precision,
  dest_lng double precision,
  trunk_w_cm numeric,
  trunk_h_cm numeric,
  trunk_l_cm numeric,
  open_seats integer,
  bookable_seats integer,
  owner_display_name text,
  is_mine boolean,
  origin_province_code text,
  dest_province_code text,
  origin_district_code text,
  dest_district_code text,
  max_detour_km numeric,
  pickup_distance_km numeric,
  dest_distance_km numeric,
  extra_km numeric,
  hide_dest boolean,
  pickup_approx boolean
)
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  uid uuid := (select auth.uid());
  want_geo boolean := (p_pickup_lat is not null and p_pickup_lng is not null)
                   or (p_dest_lat is not null and p_dest_lng is not null);
begin
  if uid is null then
    raise exception 'not authenticated';
  end if;

  if (p_pickup_lat is not null or p_pickup_lng is not null)
     and (
       p_pickup_lat is null or p_pickup_lng is null
       or p_pickup_lat not between -90 and 90
       or p_pickup_lng not between -180 and 180
     ) then
    raise exception 'พิกัดไม่ถูกต้อง ละติจูดต้องอยู่ระหว่าง -90 ถึง 90 และลองจิจูดระหว่าง -180 ถึง 180';
  end if;
  if (p_dest_lat is not null or p_dest_lng is not null)
     and (
       p_dest_lat is null or p_dest_lng is null
       or p_dest_lat not between -90 and 90
       or p_dest_lng not between -180 and 180
     ) then
    raise exception 'พิกัดไม่ถูกต้อง ละติจูดต้องอยู่ระหว่าง -90 ถึง 90 และลองจิจูดระหว่าง -180 ถึง 180';
  end if;

  return query
  select t.id,
         t.kind,
         t.vehicle_type,
         t.car_icon,
         t.route_km,
         t.depart_at,
         t.status,
         g.pickup_label,
         g.dest_label,
         g.pickup_lat,
         g.pickup_lng,
         g.dest_lat,
         g.dest_lng,
         t.trunk_w_cm,
         t.trunk_h_cm,
         t.trunk_l_cm,
         (
           select count(*)::int from public.carpool_seats s
            where s.trip_id = t.id and s.is_open and not s.is_booked
         ) as open_seats,
         (
           select count(*)::int from public.carpool_seats s
            where s.trip_id = t.id and s.is_open
         ) as bookable_seats,
         p.full_name as owner_display_name,
         (t.owner_id = uid) as is_mine,
         t.origin_province_code,
         t.dest_province_code,
         t.origin_district_code,
         t.dest_district_code,
         t.max_detour_km,
         m.pickup_distance_km,
         m.dest_distance_km,
         m.extra_km,
         g.hide_dest,
         g.pickup_approx
    from public.carpool_trips t
    join public.profiles p on p.id = t.owner_id
    join lateral private.carpool_visible_geo(t.id) g on true
    left join lateral private.carpool_search_distances(
      t.id, t.kind, t.max_detour_km,
      p_pickup_lat, p_pickup_lng, p_dest_lat, p_dest_lng, p_radius_km
    ) m on true
   where t.status in ('open', 'full')
     and t.depart_at > pg_catalog.now()
     and (p_kind is null or t.kind = p_kind)
     and (not want_geo or m.extra_km is not null)
   order by m.extra_km nulls last, t.depart_at
   limit 50;
end;
$$;

comment on function public.carpool_discover_trips(
  public.carpool_trip_kind, text, text, text, text,
  double precision, double precision, double precision, double precision, numeric
) is
  'Trip-list discovery. Open/full trips whose depart_at is still in the future. Rounded coords, is_mine, max_detour_km, nearby distances, no owner_id.';

revoke all on function public.carpool_discover_trips(
  public.carpool_trip_kind, text, text, text, text,
  double precision, double precision, double precision, double precision, numeric
) from public, anon;
grant execute on function public.carpool_discover_trips(
  public.carpool_trip_kind, text, text, text, text,
  double precision, double precision, double precision, double precision, numeric
) to authenticated, service_role;
