-- Change the same appointment atomically. A failed move leaves both the
-- original time and the salon's previous approval intact.
create function private.salon_reschedule(p_id uuid,p_start timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  a private.salon_bookings;
  svc public.salon_services;
  day_local date := (p_start at time zone 'Europe/Istanbul')::date;
  previous_start timestamptz;
begin
  select * into a from private.salon_bookings
    where id=p_id and customer_id=private.salon_user()
      and status in ('pending','confirmed') and starts_at>now()
    for update;
  if not found then
    raise exception 'Bu randevunun saati değiştirilemez.' using errcode='42501';
  end if;
  previous_start := a.starts_at;
  -- Same lock order as salon_book for leave, business, hours and catalog edits.
  perform pg_advisory_xact_lock(hashtextextended(a.staff_id::text,0));
  perform from public.businesses where id=a.business_id for share;
  perform from public.salon_hours where business_id=a.business_id
    and weekday=extract(isodow from day_local) for share;
  select * into svc from public.salon_services
    where id=a.service_id and business_id=a.business_id for share;
  if not found or not svc.active or svc.price<>a.price or svc.name<>a.service_name
    or svc.minutes*interval '1 minute'<>a.ends_at-a.starts_at then
    raise exception 'Hizmet değişti' using errcode='P0101';
  end if;
  -- Use the exact availability query behind salon_slots. Like the UI, keep
  -- the existing reservation occupied until the new slot has been validated.
  if not exists(select from private.salon_available(
      a.business_id,a.service_id,a.staff_id,day_local) where slot=p_start) then
    raise exception 'Bu saat uygun değil. Lütfen başka bir saat seçin.';
  end if;
  update private.salon_bookings
    set starts_at=p_start,ends_at=p_start+svc.minutes*interval '1 minute',status='pending'
    where id=p_id returning * into a;
  perform private.salon_notify(a,format('Saat değişikliği onay bekliyor (önceki: %s)',
    to_char(previous_start at time zone 'Europe/Istanbul','DD.MM.YYYY HH24:MI')));
  return jsonb_build_object('id',a.id);
exception when exclusion_violation then
  raise exception 'Bu saat doldu. Lütfen başka bir saat seçin.';
end;
$$;

create function public.salon_reschedule(p_id uuid,p_start timestamptz)
returns jsonb language sql set search_path='' as $$
  select private.salon_reschedule(p_id,p_start)
$$;

revoke all on function private.salon_reschedule(uuid,timestamptz),
  public.salon_reschedule(uuid,timestamptz) from public,anon;
grant execute on function private.salon_reschedule(uuid,timestamptz),
  public.salon_reschedule(uuid,timestamptz) to authenticated;
