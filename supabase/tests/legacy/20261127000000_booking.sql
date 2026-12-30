-- The existing account, business and employee tables are prerequisites.
create schema if not exists extensions;
create extension if not exists btree_gist with schema extensions;
create schema if not exists private;
grant usage on schema private to authenticated;

create table public.salon_services (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses on delete cascade,
  name text not null check (length(btrim(name)) between 1 and 100),
  price numeric(10,2) not null check (price between 0 and 99999999.99),
  minutes int not null check (minutes between 1 and 1440),
  staff_ids uuid[] check (cardinality(staff_ids)>0),
  active boolean not null default true
);
create index salon_service_list on public.salon_services(business_id,active);
create table public.salon_hours (
  business_id uuid not null references public.businesses on delete cascade,
  weekday int not null check (weekday between 1 and 7),
  opens int not null check (opens >= 0),
  closes int not null check (closes <= 1440 and closes > opens),
  primary key(business_id,weekday)
);
create table public.salon_leave (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses on delete cascade,
  staff_id uuid not null references public.profiles on delete cascade,
  starts_at timestamptz not null,
  ends_at timestamptz not null check (ends_at > starts_at),
  exclude using gist (business_id with =, staff_id with =, tstzrange(starts_at,ends_at) with &&)
);

-- Snapshot the sold service. Later catalog edits must not change a reservation.
create table private.salon_bookings (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses on delete cascade,
  customer_id uuid not null references public.profiles on delete cascade,
  staff_id uuid not null references public.profiles on delete cascade,
  service_id uuid not null references public.salon_services on delete cascade,
  service_name text not null,
  price numeric(10,2) not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null check (ends_at > starts_at),
  status text not null default 'pending' check (
    status in ('pending','confirmed','cancelled','rejected','completed','no_show')
  ),
  rating int check (rating is null or (rating between 1 and 5 and status='completed')),
  comment text check (length(comment)<=1000),
  reviewed_at timestamptz,
  -- [start,end) permits consecutive appointments. Cross-salon conflicts also count.
  exclude using gist (staff_id with =, tstzrange(starts_at,ends_at) with &&)
    where (status in ('pending','confirmed')),
  exclude using gist (customer_id with =, tstzrange(starts_at,ends_at) with &&)
    where (status in ('pending','confirmed'))
);
create index salon_business_schedule on private.salon_bookings(business_id,starts_at);
create index salon_customer_schedule on private.salon_bookings(customer_id,starts_at);
create index salon_staff_schedule on private.salon_bookings(staff_id,starts_at);
create table public.salon_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles on delete cascade,
  appointment_id uuid not null references private.salon_bookings on delete cascade,
  body text not null,
  created_at timestamptz not null default now(),
  is_read boolean not null default false
);
create index salon_notification_list on public.salon_notifications(user_id,created_at desc);

alter table public.salon_services enable row level security;
alter table public.salon_hours enable row level security;
alter table public.salon_leave enable row level security;
alter table public.salon_notifications enable row level security;
alter table private.salon_bookings enable row level security;
revoke all on public.salon_services, public.salon_hours, public.salon_leave,
  public.salon_notifications, private.salon_bookings from public,anon,authenticated;
grant select,insert,update(name,price,minutes,active,staff_ids) on public.salon_services to authenticated;
grant select,insert,update,delete on public.salon_hours to authenticated;
grant select,insert,delete on public.salon_leave to authenticated;
grant select,update(is_read) on public.salon_notifications to authenticated;

create function private.salon_user() returns uuid
language sql stable security definer set search_path='' as $$
  select id from public.profiles where id=auth.uid() and not is_blocked
$$;
create function private.salon_owner(bid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select from public.businesses where id=bid and owner_id=private.salon_user())
$$;
create function private.salon_visible(bid uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select private.salon_user() is not null and exists(
    select from public.businesses where id=bid and status='active')
$$;
create function private.salon_team(bid uuid)
returns table(id uuid,name text) language sql stable security definer set search_path='' as $$
  select distinct on (p.id) p.id,
    coalesce(nullif(btrim(team.display_name),''),nullif(btrim(p.full_name),''),b.name)::text
  from public.businesses b
  cross join lateral (
    select b.owner_id as user_id,null::text as display_name
    union all
    select e.user_id,e.display_name from public.employees e
      where e.business_id=b.id and e.is_active
  ) team
  join public.profiles p on p.id=team.user_id and not p.is_blocked
  where b.id=bid and (private.salon_visible(bid) or private.salon_owner(bid))
  order by p.id,team.display_name
$$;
create function public.salon_staff(p_business_id uuid) returns jsonb
language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(t order by t.name,t.id),'[]') from private.salon_team(p_business_id) t
$$;

create policy services_read on public.salon_services for select to authenticated
  using (active and private.salon_visible(business_id));
create policy services_manage on public.salon_services to authenticated
  using (private.salon_owner(business_id)) with check (private.salon_owner(business_id));
create policy hours_read on public.salon_hours for select to authenticated
  using (private.salon_visible(business_id));
create policy hours_manage on public.salon_hours to authenticated
  using (private.salon_owner(business_id)) with check (private.salon_owner(business_id));
create policy leave_manage on public.salon_leave to authenticated
  using (private.salon_owner(business_id) or staff_id=(select private.salon_user()))
  with check ((private.salon_owner(business_id) or staff_id=(select private.salon_user()))
    and exists (select from private.salon_team(business_id) t where t.id=staff_id));
create policy notices_own on public.salon_notifications to authenticated
  using (user_id=(select private.salon_user())) with check (user_id=(select private.salon_user()));

-- Serialize leave and booking inserts for each staff member. Appointments are
-- protected independently by the exclusion constraints, including concurrent calls.
create function private.salon_leave_check() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended(new.staff_id::text,0));
  if exists(select from private.salon_bookings a where a.staff_id=new.staff_id
    and a.business_id=new.business_id and a.status in ('pending','confirmed')
    and tstzrange(a.starts_at,a.ends_at) && tstzrange(new.starts_at,new.ends_at)) then
    raise exception 'Bu sürede bir randevu var. Önce randevuyu düzenleyin.';
  end if;
  return new;
end;
$$;
create trigger leave_check after insert on public.salon_leave
  for each row execute function private.salon_leave_check();

create function private.salon_available(bid uuid,sid uuid,staff uuid,day_local date)
returns table(slot timestamptz) language sql stable security definer set search_path='' as $$
  select t from public.salon_services s
  join public.businesses b on b.id=s.business_id
  join public.salon_hours h on h.business_id=b.id and h.weekday=extract(isodow from day_local)
  cross join lateral generate_series(
    (day_local::timestamp at time zone 'Europe/Istanbul') + h.opens * interval '1 minute',
    (day_local::timestamp at time zone 'Europe/Istanbul') + (h.closes-s.minutes) * interval '1 minute',
    interval '15 minutes') as v(t)
  where b.id=bid and b.status='active' and not coalesce(b.is_temporarily_closed,false)
    and s.id=sid and s.active and t>now()
    and (s.staff_ids is null or staff=any(s.staff_ids))
    and day_local between (now() at time zone 'Europe/Istanbul')::date
                      and (now() at time zone 'Europe/Istanbul')::date + 90
    and exists(select from private.salon_team(bid) where id=staff)
    and not exists(select from public.salon_leave l where l.staff_id=staff and l.business_id=bid
      and tstzrange(l.starts_at,l.ends_at) && tstzrange(t,t+s.minutes * interval '1 minute'))
    and not exists(select from private.salon_bookings a
      where (a.staff_id=staff or a.customer_id=auth.uid()) and a.status in ('pending','confirmed')
      and tstzrange(a.starts_at,a.ends_at) && tstzrange(t,t+s.minutes * interval '1 minute'))
$$;
create function public.salon_slots(p_business_id uuid,p_service_id uuid,p_staff_id uuid,p_day date)
returns jsonb language sql stable set search_path='' as $$
  select coalesce(jsonb_agg(slot order by slot),'[]')
  from private.salon_available(p_business_id,p_service_id,p_staff_id,p_day)
$$;

create function private.salon_notify(a private.salon_bookings, action_text text) returns void
language sql set search_path='' as $$
  insert into public.salon_notifications(user_id,appointment_id,body)
  select distinct uid,a.id,format('%s • %s • %s • %s',b.name,a.service_name,
      to_char(a.starts_at at time zone 'Europe/Istanbul','DD.MM.YYYY HH24:MI'),action_text)
  from public.businesses b cross join lateral unnest(array[b.owner_id,a.staff_id,a.customer_id]) uid
  where b.id=a.business_id and uid<>auth.uid()
$$;
create function private.salon_book(p_business_id uuid,p_service_id uuid,p_staff_id uuid,p_start timestamptz,p_price numeric,p_minutes int,p_name text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  me uuid := private.salon_user();
  day_local date := (p_start at time zone 'Europe/Istanbul')::date;
  svc public.salon_services;
  a private.salon_bookings;
begin
  if me is null or me=p_staff_id or private.salon_owner(p_business_id)
    or exists(select from public.profiles where id=me and is_admin) then
    raise exception 'Bu randevu için yetkiniz yok.';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(p_staff_id::text,0));
  perform from public.businesses where id=p_business_id for share;
  perform from public.salon_hours where business_id=p_business_id
    and weekday=extract(isodow from day_local) for share;
  select * into svc from public.salon_services where id=p_service_id and business_id=p_business_id for share;
  if found and (svc.price,svc.minutes,svc.name) is distinct from (p_price,p_minutes,p_name) then
    raise exception 'Hizmet değişti' using errcode='P0101';
  end if;
  if not found or not exists(select from private.salon_available(
       p_business_id,p_service_id,p_staff_id,day_local) where slot=p_start) then
    raise exception 'Bu saat uygun değil. Lütfen başka bir saat seçin.';
  end if;
  insert into private.salon_bookings
    (business_id,customer_id,staff_id,service_id,service_name,price,starts_at,ends_at)
  values (p_business_id,me,p_staff_id,p_service_id,svc.name,svc.price,p_start,
          p_start+svc.minutes*interval '1 minute') returning * into a;
  perform private.salon_notify(a,'Yeni randevu talebi');
  return jsonb_build_object('id',a.id);
exception when exclusion_violation then
  raise exception 'Bu saat doldu. Lütfen başka bir saat seçin.';
end;
$$;
create function public.salon_book(p_business_id uuid,p_service_id uuid,p_staff_id uuid,p_start timestamptz,p_price numeric,p_minutes int,p_name text)
returns jsonb language sql set search_path='' as $$
  select private.salon_book(p_business_id,p_service_id,p_staff_id,p_start,p_price,p_minutes,p_name)
$$;

create function private.salon_status(p_id uuid,p_status text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
  me uuid := private.salon_user();
  a private.salon_bookings;
  manager boolean;
begin
  select * into a from private.salon_bookings where id=p_id for update;
  if not found then raise exception 'Bu durum değişikliğine izin verilmiyor.'; end if;
  manager := private.salon_owner(a.business_id) or (me=a.staff_id
    and exists(select from private.salon_team(a.business_id) where id=me));
  if me is null or (
    (p_status='cancelled' and
      ((a.status='pending' and me=a.customer_id)
        or (a.status='confirmed' and a.starts_at>now() and (manager or me=a.customer_id))))
    or (manager and a.status='pending' and
      (p_status='rejected' or (p_status='confirmed' and a.starts_at>now())))
    or (manager and a.status='confirmed' and a.starts_at<=now()
      and p_status in ('completed','no_show'))
  ) is not true then
    raise exception 'Bu durum değişikliğine izin verilmiyor.';
  end if;
  update private.salon_bookings set status=p_status where id=p_id;
  perform private.salon_notify(a,case p_status
    when 'confirmed' then 'Randevu onaylandı'
    when 'rejected' then 'Talep reddedildi'
    when 'cancelled' then 'Randevu iptal edildi'
    when 'completed' then 'Hizmet tamamlandı'
    when 'no_show' then 'Müşteri gelmedi' end);
  return jsonb_build_object('id',a.id);
end;
$$;
create function public.salon_status(p_id uuid,p_status text)
returns jsonb language sql set search_path='' as $$
  select private.salon_status(p_id,p_status)
$$;

create function private.salon_review(p_id uuid,p_rating int,p_comment text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a private.salon_bookings;
begin
  update private.salon_bookings set rating=p_rating,comment=btrim(p_comment),reviewed_at=now()
  where id=p_id and customer_id=private.salon_user() and status='completed'
    and rating is null and p_rating between 1 and 5 and length(coalesce(p_comment,''))<=1000
  returning * into a;
  if not found then raise exception 'Değerlendirme kaydedilemedi.'; end if;
  perform private.salon_notify(a,'Yeni değerlendirme');
  return jsonb_build_object('id',a.id);
end;
$$;
create function public.salon_review(p_id uuid,p_rating int,p_comment text)
returns jsonb language sql set search_path='' as $$
  select private.salon_review(p_id,p_rating,p_comment)
$$;

create function private.salon_appointments() returns jsonb
language sql stable security definer set search_path='' as $$
  with mine as (
    select a.id,a.business_id,b.name as business_name,a.customer_id,
      coalesce(nullif(c.full_name,''),'Müşteri') as customer_name,a.staff_id,
      coalesce((select min(nullif(e.display_name,'')) from public.employees e
        where e.user_id=a.staff_id and e.business_id=a.business_id and e.is_active),
        nullif(s.full_name,''),b.name) as staff_name,a.service_id,
      a.service_name,a.price,a.starts_at,a.ends_at,a.status,a.rating,a.comment
    from private.salon_bookings a
    join public.businesses b on b.id=a.business_id
    join public.profiles s on s.id=a.staff_id
    join public.profiles c on c.id=a.customer_id
    where (select private.salon_user()) in (a.customer_id,b.owner_id)
      or (a.staff_id=(select private.salon_user()) and exists(
        select from public.employees e where e.user_id=a.staff_id
          and e.business_id=a.business_id and e.is_active))
  ) select coalesce(jsonb_agg(m order by m.starts_at desc),'[]') from mine m
$$;
create function public.salon_appointments() returns jsonb
language sql stable set search_path='' as $$
  select private.salon_appointments()
$$;

create function private.salon_reviews(p_business_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
  with reviews as (
    select a.rating,a.comment,coalesce((select min(nullif(e.display_name,'')) from public.employees e
      where e.user_id=a.staff_id and e.business_id=a.business_id and e.is_active),
      nullif(s.full_name,''),'Kuaför') as staff_name,
      a.service_name,a.reviewed_at as created_at
    from private.salon_bookings a join public.profiles s on s.id=a.staff_id
    where a.business_id=p_business_id and a.rating is not null
      and private.salon_visible(p_business_id)
  ) select coalesce(jsonb_agg(r order by r.created_at desc),'[]') from reviews r
$$;
create function public.salon_reviews(p_business_id uuid) returns jsonb
language sql stable set search_path='' as $$
  select private.salon_reviews(p_business_id)
$$;

revoke all on function private.salon_notify(private.salon_bookings,text),
  private.salon_leave_check() from public,anon,authenticated;
revoke all on function private.salon_user(),private.salon_owner(uuid),private.salon_visible(uuid),
  private.salon_team(uuid),public.salon_staff(uuid),
  private.salon_available(uuid,uuid,uuid,date),public.salon_slots(uuid,uuid,uuid,date),
  private.salon_book(uuid,uuid,uuid,timestamptz,numeric,int,text),public.salon_book(uuid,uuid,uuid,timestamptz,numeric,int,text),
  private.salon_status(uuid,text),public.salon_status(uuid,text),
  private.salon_review(uuid,int,text),public.salon_review(uuid,int,text),
  private.salon_appointments(),public.salon_appointments(),
  private.salon_reviews(uuid),public.salon_reviews(uuid) from public,anon;
grant execute on function private.salon_user(),private.salon_owner(uuid),private.salon_visible(uuid),
  private.salon_team(uuid),public.salon_staff(uuid),
  private.salon_available(uuid,uuid,uuid,date),public.salon_slots(uuid,uuid,uuid,date),
  private.salon_book(uuid,uuid,uuid,timestamptz,numeric,int,text),public.salon_book(uuid,uuid,uuid,timestamptz,numeric,int,text),
  private.salon_status(uuid,text),public.salon_status(uuid,text),
  private.salon_review(uuid,int,text),public.salon_review(uuid,int,text),
  private.salon_appointments(),public.salon_appointments(),
  private.salon_reviews(uuid),public.salon_reviews(uuid) to authenticated;
