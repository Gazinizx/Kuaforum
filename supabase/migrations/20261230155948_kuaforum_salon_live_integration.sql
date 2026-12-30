-- Compatibility layer for the deployed Kuaförüm schema. No copying or backfill.
-- The original services, employees, appointments, reviews and notification
-- tables remain authoritative. Apply before the other compat scripts.
alter table public.services add column if not exists staff_ids uuid[];
alter table public.appointments add column if not exists booked_price numeric;
alter table public.appointments add column if not exists booked_service_name text;

create or replace function private.salon_user() returns uuid
language sql stable security definer set search_path='' as $$
  select id from public.profiles where id=auth.uid() and not is_blocked
$$;
create or replace function private.salon_owner(bid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select from public.businesses where id=bid and owner_id=private.salon_user())
$$;
create or replace function private.salon_visible(bid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select private.salon_user() is not null and exists(
    select from public.businesses where id=bid and status='active')
$$;

-- Flutter uses a profile ID for staff, while existing booking functions use
-- the salon-specific employee ID. Never invent an employee for an owner.
create or replace function public.salon_staff(p_business_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id',e.user_id,'name',coalesce(nullif(e.display_name,''),'Uzman'))
    order by e.display_name,e.id),'[]')
  from public.employees e join public.profiles p on p.id=e.user_id and not p.is_blocked
  where e.business_id=p_business_id and e.is_active and private.salon_visible(p_business_id)
$$;

-- Share the server schedule (working hours, breaks, leave, occupied time).
-- The existing booking API also requires alignment to the salon opening.
create or replace function private.salon_open_slots(bid uuid,sid uuid,staff uuid,day_local date)
returns table(employee uuid,starts timestamptz,ends timestamptz)
language plpgsql stable security definer set search_path='' as $$
declare eid uuid; opening time; step_minutes int;
begin
  if not private.salon_visible(bid) or day_local is null
    or day_local not between (now() at time zone 'Europe/Istanbul')::date
                        and (now() at time zone 'Europe/Istanbul')::date+90 then return; end if;
  select e.id,h.opens_at,coalesce(b.appointment_interval_minutes,30)
  into eid,opening,step_minutes
  from public.employees e
  join public.businesses b on b.id=e.business_id and not b.is_temporarily_closed
  join public.business_hours h on h.business_id=b.id and not h.is_closed
    and h.weekday=extract(dow from day_local)
  join public.services s on s.business_id=b.id and s.id=sid and s.is_active
  join public.profiles p on p.id=e.user_id and not p.is_blocked
  where e.business_id=bid and e.user_id=staff and e.is_active
    and (s.staff_ids is null or staff=any(s.staff_ids))
  order by e.id limit 1;
  if not found then return; end if;
  return query
    select eid,t.slot_start,t.slot_end
    from private.get_available_appointment_slots(bid,eid,sid,day_local) t
    where mod(extract(epoch from ((t.slot_start at time zone 'Europe/Istanbul')::time-opening))::int,
              step_minutes*60)=0
      and not exists(select from public.appointments a where a.customer_id=auth.uid()
        and a.status in ('pending','confirmed') and a.starts_at<t.slot_end and a.ends_at>t.slot_start);
end;
$$;

create or replace function public.salon_slots(p_business_id uuid,p_service_id uuid,p_staff_id uuid,p_day date)
returns jsonb language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(starts order by starts),'[]')
  from private.salon_open_slots(p_business_id,p_service_id,p_staff_id,p_day)
$$;

create or replace function public.salon_book(p_business_id uuid,p_service_id uuid,p_staff_id uuid,
  p_start timestamptz,p_price numeric,p_minutes int,p_name text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare me uuid:=private.salon_user(); eid uuid; aid uuid; svc public.services;
begin
  if me is null or me=p_staff_id or private.salon_owner(p_business_id) or private.is_admin() then
    raise exception 'Bu randevu için yetkiniz yok.' using errcode='42501';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text,1));
  perform pg_advisory_xact_lock(hashtextextended(p_staff_id::text,0));
  perform from public.businesses where id=p_business_id for share;
  select * into svc from public.services where id=p_service_id and business_id=p_business_id
    and is_active for share;
  if not found or (svc.price,svc.duration_minutes,svc.name) is distinct from (p_price,p_minutes,p_name)
    then raise exception 'Hizmet değişti' using errcode='P0101'; end if;
  select employee into eid from private.salon_open_slots(
    p_business_id,p_service_id,p_staff_id,(p_start at time zone 'Europe/Istanbul')::date)
    where starts=p_start;
  if not found then raise exception 'Bu saat uygun değil.'; end if;
  -- Existing policy determines immediate confirmation vs special approval.
  aid:=private.book_appointment(p_business_id,eid,p_service_id,p_start,null);
  return jsonb_build_object('id',aid);
end;
$$;

create or replace function public.salon_appointments() returns jsonb
language sql stable security definer set search_path='' as $$
  with mine as (
    select a.id,a.business_id,b.name as business_name,a.customer_id,
      coalesce(nullif(c.full_name,''),'Müşteri') as customer_name,e.user_id as staff_id,
      coalesce(nullif(e.display_name,''),'Uzman') as staff_name,a.service_id,
      coalesce(a.booked_service_name,s.name) as service_name,
      coalesce(a.booked_price,s.price) as price,(a.booked_price is not null and a.booked_service_name is not null and e.user_id is not null and e.is_active) as can_reschedule,a.starts_at,a.ends_at,a.status,r.rating,r.body as comment
    from public.appointments a join public.businesses b on b.id=a.business_id
    join public.profiles c on c.id=a.customer_id
    join public.employees e on e.id=a.employee_id and e.business_id=a.business_id
    join public.services s on s.id=a.service_id and s.business_id=a.business_id
    left join public.business_reviews r on r.appointment_id=a.id
    where (select private.salon_user()) in (a.customer_id,b.owner_id)
      or (e.is_active and e.user_id=(select private.salon_user()))
  ) select coalesce(jsonb_agg(m order by m.starts_at desc),'[]') from mine m
$$;

create or replace function public.salon_status(p_id uuid,p_status text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a public.appointments; me uuid:=private.salon_user(); manager boolean;
begin
  if me is null then raise exception 'Yetkisiz işlem' using errcode='42501'; end if;
  select * into a from public.appointments where id=p_id for update;
  manager:=private.salon_owner(a.business_id) or exists(select from public.employees
    where id=a.employee_id and user_id=me and is_active and business_id=a.business_id);
  if p_status='cancelled' and ((me=a.customer_id and a.status='pending') or
    (a.status='confirmed' and a.starts_at>now() and (manager or me=a.customer_id))) then
    perform private.cancel_appointment(p_id);
  elsif manager and a.status='pending' and a.requires_business_approval
      and (p_status='rejected' or (p_status='confirmed' and a.starts_at>now())) then
    perform private.review_appointment_request(p_id,
      case when p_status='confirmed' then 'approve' else 'reject' end);
  elsif manager and a.status='confirmed' and a.starts_at<=now()
    and p_status in ('completed','no_show') then
    perform private.update_appointment_status(p_id,p_status);
  else
    raise exception 'Bu durum değişikliğine izin verilmiyor.' using errcode='42501';
  end if;
  return jsonb_build_object('id',a.id);
end;
$$;

create or replace function public.salon_review(p_id uuid,p_rating int,p_comment text)
returns jsonb language plpgsql set search_path='' as $$
begin
  insert into public.business_reviews(appointment_id,business_id,customer_id,rating,body)
    select id,business_id,customer_id,p_rating,btrim(coalesce(p_comment,''))
    from public.appointments where id=p_id and customer_id=auth.uid() and status='completed';
  if not found then raise exception 'Değerlendirme kaydedilemedi.'; end if;
  return jsonb_build_object('id',p_id);
end;
$$;
create or replace function public.salon_reviews(p_business_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  with reviews as (
    select r.rating,r.body as comment,coalesce(nullif(e.display_name,''),'Uzman') as staff_name,
      coalesce(a.booked_service_name,s.name) as service_name,r.created_at
    from public.business_reviews r join public.appointments a on a.id=r.appointment_id
    join public.employees e on e.id=a.employee_id
    join public.services s on s.id=a.service_id
    where r.business_id=p_business_id and a.business_id=p_business_id
      and a.status='completed' and private.salon_visible(p_business_id)
  ) select coalesce(jsonb_agg(r order by r.created_at desc),'[]') from reviews r
$$;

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
  select ends into new_end from private.salon_open_slots(a.business_id,a.service_id,
    staff,(p_start at time zone 'Europe/Istanbul')::date)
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

create or replace view public.salon_notifications with (security_invoker=true) as
  select id,user_id,appointment_id,title,body,created_at,(read_at is not null) as is_read
  from public.notifications where user_id=private.salon_user();
create or replace function private.salon_notification_read() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  update public.notifications set read_at=case when new.is_read then coalesce(read_at,now()) end
    where id=old.id and user_id=private.salon_user();
  if not found then return null; end if;
  return new;
end;
$$;
create or replace trigger salon_mark_read instead of update on public.salon_notifications
  for each row execute function private.salon_notification_read();
revoke all on public.salon_notifications from public,anon,authenticated;
grant select,update(is_read) on public.salon_notifications to authenticated;
revoke all on function private.salon_open_slots(uuid,uuid,uuid,date),
  private.salon_notification_read() from public,anon,authenticated;
revoke all on function private.salon_user(),private.salon_owner(uuid),private.salon_visible(uuid),
  public.salon_staff(uuid),public.salon_slots(uuid,uuid,uuid,date),
  public.salon_book(uuid,uuid,uuid,timestamptz,numeric,int,text),
  public.salon_appointments(),public.salon_status(uuid,text),
  public.salon_review(uuid,int,text),public.salon_reviews(uuid),
  public.salon_reschedule(uuid,timestamptz) from public,anon;
grant execute on function private.salon_user(),private.salon_owner(uuid),private.salon_visible(uuid),
  public.salon_staff(uuid),public.salon_slots(uuid,uuid,uuid,date),
  public.salon_book(uuid,uuid,uuid,timestamptz,numeric,int,text),
  public.salon_appointments(),public.salon_status(uuid,text),
  public.salon_review(uuid,int,text),public.salon_reviews(uuid),
  public.salon_reschedule(uuid,timestamptz) to authenticated;

-- The pre-existing API also inserts directly into appointments. Apply the
-- same assignment and customer overlap rules there. Status-only operations
-- such as cancelling or completing an existing appointment remain unaffected.
create or replace function private.salon_guard_time() returns trigger
language plpgsql security definer set search_path='' as $$
declare
  staff uuid;
  svc public.services;
begin
  if new.status not in ('pending','confirmed') then return new; end if;
  if tg_op='UPDATE' and
    (new.employee_id,new.service_id,new.customer_id,new.business_id,new.starts_at,new.ends_at)
    is not distinct from
    (old.employee_id,old.service_id,old.customer_id,old.business_id,old.starts_at,old.ends_at)
  then return new; end if;

  select user_id into staff from public.employees where id=new.employee_id;
  if staff is null then raise exception 'Çalışan bulunamadı.'; end if;
  perform pg_advisory_xact_lock(hashtextextended(new.customer_id::text,1));
  perform pg_advisory_xact_lock(hashtextextended(staff::text,0));
  perform from public.employees e join public.profiles p on p.id=e.user_id
    where e.id=new.employee_id and e.business_id=new.business_id and e.is_active
      and e.user_id=staff and not p.is_blocked for share of e;
  if not found then raise exception 'Çalışan aktif değil.'; end if;
  select * into svc from public.services where id=new.service_id
    and business_id=new.business_id and is_active for share;
  if not found or (svc.staff_ids is not null and (staff=any(svc.staff_ids)) is not true)
  then raise exception 'Bu uzman seçili hizmeti vermiyor.'; end if;
  if exists(select from public.appointments a where (a.customer_id=new.customer_id or a.employee_id=new.employee_id)
      and a.id<>new.id and a.status in ('pending','confirmed')
      and a.starts_at<new.ends_at and a.ends_at>new.starts_at)
    or exists(select from public.employee_time_off t where t.employee_id=new.employee_id
      and t.status='approved' and t.starts_at<new.ends_at and t.ends_at>new.starts_at)
  then raise exception 'Bu saatte başka bir randevu veya izin var.' using errcode='23P01'; end if;
  if tg_op='INSERT' then
    new.booked_price:=svc.price;
    new.booked_service_name:=svc.name;
  end if;
  return new;
end;
$$;
revoke all on function private.salon_guard_time() from public,anon,authenticated;
create or replace trigger salon_guard_time before insert or update of
  business_id,customer_id,employee_id,service_id,starts_at,ends_at on public.appointments
  for each row execute function private.salon_guard_time();
-- Apply after compat/booking.sql. Reuse existing salon, service and leave records.
create or replace function private.salon_add_leave(p_business_id uuid,p_staff_id uuid,p_start timestamptz,p_end timestamptz)
returns void language plpgsql security definer set search_path='' as $$
declare
  actor uuid := auth.uid();
  staff uuid;
  owner boolean;
begin
  if actor is null or not coalesce(public.is_current_user_active(),false) then
    raise exception 'Yetkisiz işlem' using errcode='42501';
  end if;
  select e.id,b.owner_id=actor into strict staff,owner
    from public.employees e join public.businesses b on b.id=e.business_id
    where b.id=p_business_id and b.status='active' and e.user_id=p_staff_id
      and e.is_active and actor in (e.user_id,b.owner_id);
  if p_start is null or p_end is null or p_end<=p_start or p_end<=now()
    or (not owner and p_start<=now()) then
    raise exception 'Geçersiz izin aralığı';
  end if;
  insert into public.employee_time_off(employee_id,starts_at,ends_at,status,reviewed_by)
    values(staff,p_start,p_end,case when owner then 'approved' else 'pending' end,
      case when owner then actor end);
end $$;

create or replace function public.salon_add_leave(p_business_id uuid,p_staff_id uuid,p_start timestamptz,p_end timestamptz)
returns void language sql security invoker set search_path='' as $$
  select private.salon_add_leave(p_business_id,p_staff_id,p_start,p_end)
$$;
revoke all on function private.salon_add_leave(uuid,uuid,timestamptz,timestamptz),
  public.salon_add_leave(uuid,uuid,timestamptz,timestamptz) from public,anon;
grant execute on function private.salon_add_leave(uuid,uuid,timestamptz,timestamptz),
  public.salon_add_leave(uuid,uuid,timestamptz,timestamptz) to authenticated;

-- RLS continues to govern the existing owner review workflow.
create or replace function private.salon_leave_conflict()
returns trigger language plpgsql security definer set search_path='' as $$
declare staff uuid;
begin
  if new.status<>'approved' then return new; end if;
  select user_id into strict staff from public.employees
    where id=new.employee_id and user_id is not null and is_active;
  perform pg_advisory_xact_lock(hashtextextended(staff::text,0));
  if exists(select from public.appointments where employee_id=new.employee_id
      and status in ('pending','confirmed') and starts_at<new.ends_at and ends_at>new.starts_at)
    or exists(select from public.employee_time_off where employee_id=new.employee_id
      and id<>new.id and status='approved' and starts_at<new.ends_at and ends_at>new.starts_at)
  then raise exception 'İzin veya randevu çakışması' using errcode='23P01'; end if;
  return new;
end $$;
revoke all on function private.salon_leave_conflict() from public,anon,authenticated;
create or replace trigger salon_leave_conflict before insert or update of status,employee_id,starts_at,ends_at
  on public.employee_time_off for each row execute function private.salon_leave_conflict();

create or replace function private.salon_validate_assignment()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.staff_ids is not null and (cardinality(new.staff_ids)=0 or exists(
    select from unnest(new.staff_ids) member where not exists(
      select from public.employees e where e.business_id=new.business_id and e.user_id=member and e.is_active
    )
  )) then raise exception 'Geçersiz uzman seçimi'; end if;
  return new;
end $$;
revoke all on function private.salon_validate_assignment() from public,anon,authenticated;
create or replace trigger salon_validate_assignment before insert or update of staff_ids,business_id
  on public.services for each row execute function private.salon_validate_assignment();
-- Additive integration with the existing salon schema. No account changes.
create table public.salon_favorites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  business_id uuid not null references public.businesses(id) on delete cascade,
  primary key (user_id,business_id)
);
alter table public.salon_favorites enable row level security;
revoke all on public.salon_favorites from public,anon,authenticated;
grant select,insert,delete on public.salon_favorites to authenticated;
create policy own_favorites on public.salon_favorites to authenticated
 using(user_id=(select auth.uid()) and (select public.is_current_user_active()))
 with check(user_id=(select auth.uid()) and (select public.is_current_user_active())
   and exists(select from public.businesses b where b.id=business_id and b.status='active'));

-- Participants, including direct chats with no customer_id. Table RLS remains effective.
create function public.salon_inbox()
returns table(id uuid,employee_id uuid,peer_name text,business_name text,last_message text,last_message_at timestamptz)
language sql stable security invoker set search_path='' as $$
  select c.id,c.employee_id,
    coalesce(peer.salon,peer.person,'Sohbet')::text,
    coalesce(b.name,peer.salon,'Doğrudan mesaj')::text,
    coalesce(latest.body,'Sohbet başladı')::text,
    coalesce(latest.created_at,c.updated_at)
  from public.conversations c
  left join public.businesses b on b.id=c.business_id
  left join lateral (
    select nullif(p.full_name,'') as person, bp.name as salon
    from public.conversation_participants cp
    left join public.public_profiles p on p.id=cp.user_id
    left join public.businesses bp on bp.id=cp.business_id and bp.owner_id=cp.user_id
    where cp.conversation_id=c.id and cp.user_id<>(select auth.uid())
    order by cp.user_id limit 1
  ) peer on true
  left join lateral (
    select m.body,m.created_at from public.messages m
    where m.conversation_id=c.id and not exists(
      select from public.message_hidden_for_me h where h.message_id=m.id and h.user_id=(select auth.uid()))
    order by m.created_at desc,m.id desc limit 1
  ) latest on true
  where (select public.is_current_user_active()) and exists (
    select from public.conversation_participants me where me.conversation_id=c.id and me.user_id=(select auth.uid()))
  order by 6 desc nulls last,c.id
$$;

create function public.salon_invite_name(p_code text) returns text
language sql stable security definer set search_path='' as $$
  select b.name from public.employee_invites i
  join public.employees e on e.id=i.employee_id
  join public.businesses b on b.id=e.business_id
  where public.is_current_user_active() and i.invite_code=upper(btrim(p_code))
    and i.claimed_at is null and i.expires_at>now() and e.user_id is null and e.is_active
    and b.status='active' and b.owner_id<>auth.uid()
$$;

create function public.salon_remove_staff(p_business_id uuid,p_staff_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare eid uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended(p_staff_id::text,0));
  select e.id into strict eid from public.employees e join public.businesses b on b.id=e.business_id
   where b.owner_id=auth.uid() and b.status='active' and e.is_active and e.business_id=p_business_id
     and e.user_id=p_staff_id and e.user_id<>auth.uid() and public.is_current_user_active()
   for update of e;
  if exists(select from public.appointments a where a.employee_id=eid
      and a.status in ('pending','confirmed') and a.ends_at>now()) then
    raise exception 'Çalışanın açık randevuları var.' using errcode='P0102';
  end if;
  perform private.remove_employee(eid);
end $$;

create function public.salon_profile(p_name text) returns void
language plpgsql security definer set search_path='' as $$
begin
  if public.is_current_user_active() is not true or p_name is null or length(btrim(p_name)) not between 2 and 80 then
    raise exception 'Ad soyad geçersiz';
  end if;
  update public.profiles set full_name=btrim(p_name) where id=auth.uid();
  update public.employees set display_name=btrim(p_name) where user_id=auth.uid() and is_active;
end $$;

-- Keep report details admin-only. Hidden posts must be excluded from every feed.
create function private.salon_post_visible(pid uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select not exists(select from public.feed_reports where post_id=pid and status='actioned')
$$;
create policy salon_moderation on public.feed_posts as restrictive for select to authenticated
 using (private.salon_post_visible(id));
create function public.salon_moderate(p_id uuid,p_hide boolean) returns void
language plpgsql security definer set search_path='' as $$
begin
 if private.is_admin() is not true or p_hide is null then raise insufficient_privilege; end if;
 update public.feed_reports set status=case when p_hide then 'actioned' else 'dismissed' end
 where id=p_id and status='pending';
 if not found then raise exception 'Bildirim daha önce incelendi';end if;
end $$;

revoke all on function public.salon_inbox(),public.salon_invite_name(text),
  public.salon_remove_staff(uuid,uuid),public.salon_profile(text),private.salon_post_visible(uuid),
  public.salon_moderate(uuid,boolean) from public,anon;
grant execute on function public.salon_inbox(),public.salon_invite_name(text),
  public.salon_remove_staff(uuid,uuid),public.salon_profile(text),private.salon_post_visible(uuid),
  public.salon_moderate(uuid,boolean) to authenticated;
-- Read-only administration. IDs stay server-side for stable ordering.
create function public.salon_directory(
  p_search text default '',
  p_role text default '',
  p_blocked boolean default null,
  p_page integer default 0
) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  term text;
begin
  if not private.salon_admin() then
    raise insufficient_privilege using message='Yönetici yetkisi gerekli.';
  end if;
  if p_search is null or length(p_search)>100 or p_role is null or
     p_role not in ('','admin','business_owner','employee','customer') or
     p_page is null or p_page<0 then
    raise invalid_parameter_value;
  end if;
  term := lower(translate(btrim(p_search),'İIıŞşÇçÖöÜüĞğ','iiissccoouugg'));
  return (
    with teams as (
      select owner_id as uid, name as salon, false as employee from public.businesses
      union all
      select e.user_id, b.name, true from public.employees e
        join public.businesses b on b.id=e.business_id where e.is_active
    ), links as (
      select uid, bool_or(employee) as employee,
        string_agg(distinct salon, ', ' order by salon) as salons
      from teams group by uid
    ), directory as (
      select p.id, coalesce(nullif(btrim(p.full_name),''),'İsimsiz kullanıcı') as name,
        coalesce(p.is_blocked,false) as blocked, coalesce(l.salons,'') as salons,
        case when p.is_admin then 'admin'
             when l.employee and p.account_type<>'business_owner' then 'employee'
             when p.account_type='business_owner' then 'business_owner'
             else 'customer' end as role
      from public.profiles p left join links l on l.uid=p.id
    ), filtered as (
      select * from directory d
        where (p_role='' or d.role=p_role)
          and (p_blocked is null or d.blocked=p_blocked)
          and strpos(lower(translate(d.name||' '||d.salons,'İIıŞşÇçÖöÜüĞğ','iiissccoouugg')),term)>0
    ), page_rows as (
      select * from filtered order by name,id limit 30 offset p_page::bigint*30
    )
    select jsonb_build_object(
      'total',(select count(*) from directory),
      'blocked',(select count(*) from directory where blocked),
      'matches',(select count(*) from filtered),
      'users',coalesce((select jsonb_agg(jsonb_build_object(
        'name',name,'role',role,'blocked',blocked,'salons',salons
      ) order by name,id) from page_rows),'[]'::jsonb)
    )
  );
end
$$;
revoke all on function public.salon_directory(text,text,boolean,integer) from public,anon;
grant execute on function public.salon_directory(text,text,boolean,integer) to authenticated;
