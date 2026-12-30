-- Generate the grid from the SALON opening, then intersect it with employee
-- availability. An employee opening at 09:15 can still take a 09:30 booking.
-- When moving a booking only the caller's specific appointment is exempt.
create or replace function private.salon_slot_candidates(
  bid uuid, sid uuid, staff uuid, day_local date, moving uuid
) returns table(employee uuid, starts timestamptz, ends timestamptz)
language sql stable security definer set search_path='' as $$
  with schedule as (
    select e.id as eid, h.opens_at as grid_start,
      greatest(h.opens_at,w.opens_at) as first_time,
      least(h.closes_at,w.closes_at) as last_time,
      make_interval(mins=>s.duration_minutes) as duration,
      make_interval(mins=>coalesce(b.appointment_interval_minutes,30)) as step_size
    from public.businesses b
    join public.business_hours h on h.business_id=b.id and not h.is_closed
      and h.weekday=extract(dow from day_local)
    join public.services s on s.id=sid and s.business_id=b.id and s.is_active
      and (s.staff_ids is null or staff=any(s.staff_ids))
    join public.employees e on e.business_id=b.id and e.user_id=staff and e.is_active
    join public.profiles p on p.id=e.user_id and not p.is_blocked
    left join public.employee_working_hours w on w.employee_id=e.id and w.weekday=h.weekday
    where b.id=bid and not b.is_temporarily_closed and private.salon_visible(bid)
      and w.is_closed is not true
      and day_local between (now() at time zone 'Europe/Istanbul')::date
                        and (now() at time zone 'Europe/Istanbul')::date+90
      and (moving is null or exists(
        select from public.appointments a where a.id=moving and a.customer_id=auth.uid()
          and a.business_id=bid and a.employee_id=e.id and a.service_id=sid
          and a.starts_at>now() and a.status in ('confirmed','pending')
          and a.booked_price=s.price and a.booked_service_name=s.name
          and a.ends_at-a.starts_at=make_interval(mins=>s.duration_minutes)))
    order by e.id limit 1
  ), candidates as (
    select d.eid, slot at time zone 'Europe/Istanbul' as t1,
      (slot+d.duration) at time zone 'Europe/Istanbul' as t2
    from schedule d cross join lateral generate_series(
      day_local+d.grid_start, day_local+d.last_time-d.duration, d.step_size) slot
    where slot>=day_local+d.first_time and not exists(
      select from public.business_breaks br where br.business_id=bid
        and br.weekday=extract(dow from day_local)
        and day_local+br.starts_at<slot+d.duration and day_local+br.ends_at>slot)
  )
  select c.eid,c.t1,c.t2 from candidates c
  where c.t1>now() and not exists(
    select from public.employee_time_off t where t.employee_id=c.eid
      and t.status='approved' and t.starts_at<c.t2 and t.ends_at>c.t1)
    and not exists(
      select from public.appointments a where (a.customer_id=auth.uid() or a.employee_id=c.eid)
        and a.status in ('pending','confirmed') and a.starts_at<c.t2 and a.ends_at>c.t1
        and (a.id is distinct from moving or a.starts_at=c.t1))
$$;
revoke all on function private.salon_slot_candidates(uuid,uuid,uuid,date,uuid)
  from public,anon,authenticated;

create or replace function private.salon_open_slots(bid uuid,sid uuid,staff uuid,day_local date)
returns table(employee uuid,starts timestamptz,ends timestamptz)
language sql stable security definer set search_path='' as $$
  select * from private.salon_slot_candidates(bid,sid,staff,day_local,null)
$$;

create or replace function public.salon_reschedule_slots(p_id uuid,p_day date)
returns jsonb language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(t.starts order by t.starts),'[]')
  from public.appointments a join public.employees e on e.id=a.employee_id
  cross join lateral private.salon_slot_candidates(a.business_id,a.service_id,e.user_id,p_day,a.id) t
  where a.id=p_id and a.customer_id=private.salon_user()
$$;
revoke all on function public.salon_reschedule_slots(uuid,date) from public,anon;
grant execute on function public.salon_reschedule_slots(uuid,date) to authenticated;

create or replace function public.salon_reschedule(p_id uuid,p_start timestamptz)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  me uuid:=private.salon_user(); a public.appointments; staff uuid; svc public.services;
  new_end timestamptz; salon_owner uuid;
begin
  if me is null then raise exception 'Yetkisiz işlem' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text,1));
  select * into a from public.appointments where id=p_id and customer_id=me
    and status in ('pending','confirmed') and starts_at>now() for update;
  if not found then raise exception 'Randevu değiştirilemez.' using errcode='42501'; end if;
  select user_id into staff from public.employees where id=a.employee_id and is_active;
  if staff is null then raise exception 'Çalışan aktif değil.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(staff::text,0));
  select owner_id into salon_owner from public.businesses where id=a.business_id for share;
  select * into svc from public.services where id=a.service_id and business_id=a.business_id
    and is_active for share;
  -- Legacy appointments have no price or name snapshot. Do not implicitly
  -- accept current terms on the customer's behalf for these appointments.
  if not found or svc.price is distinct from a.booked_price
    or svc.name is distinct from a.booked_service_name
    or svc.duration_minutes*interval '1 minute'<>a.ends_at-a.starts_at then
    raise exception 'Hizmet değişti' using errcode='P0101';
  end if;
  select ends into new_end from private.salon_slot_candidates(a.business_id,a.service_id,
    staff,(p_start at time zone 'Europe/Istanbul')::date,a.id)
    where employee=a.employee_id and starts=p_start;
  if not found then raise exception 'Bu saat uygun değil.'; end if;
  update public.appointments set starts_at=p_start,ends_at=new_end,
    status='pending',requires_business_approval=true where id=p_id;
  insert into public.notifications(user_id,appointment_id,title,body,category)
    select distinct recipient,p_id,'Saat değişikliği',
      format('%s • %s → %s • Salon onayı bekleniyor',svc.name,
        to_char(a.starts_at at time zone 'Europe/Istanbul','DD.MM.YYYY HH24:MI'),
        to_char(p_start at time zone 'Europe/Istanbul','DD.MM.YYYY HH24:MI')),'appointment'
    from unnest(array[staff,salon_owner,me]) recipient where recipient is not null;
  return jsonb_build_object('id',p_id);
exception when exclusion_violation then
  raise exception 'Bu saat doldu. Lütfen başka bir saat seçin.';
end;
$$;

-- The existing notification trigger handles all other terminal statuses.
create or replace function private.salon_notify_no_show() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into public.notifications(user_id,appointment_id,title,body,category)
    values(new.customer_id,new.id,'Randevuya katılmadığın bildirildi',
      format('Salon %s tarihli randevuna katılmadığını bildirdi. Hata varsa salonla iletişime geçebilirsin.',
        to_char(new.starts_at at time zone 'Europe/Istanbul','DD.MM.YYYY HH24:MI')),'appointment');
  return new;
end;
$$;
revoke all on function private.salon_notify_no_show() from public,anon,authenticated;
create or replace trigger salon_notify_no_show after update of status on public.appointments
  for each row when (new.status='no_show' and old.status is distinct from new.status)
  execute function private.salon_notify_no_show();
