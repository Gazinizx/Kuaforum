-- Disposable empty PostgreSQL only. First load ../booking_fixture.sql,
-- then this file, inbox_fixture.sql, live migrations and booking.sql. Never deploy these stubs.
create schema private;
grant usage on schema private to authenticated;
create function private.is_admin() returns bool language sql as $$select false$$;
create function private.is_current_user_active() returns bool language sql as $$select true$$;
create function public.is_current_user_active() returns bool language sql as $$select true$$;
alter table public.businesses add column appointment_interval_minutes int default 30;
create table public.services(id uuid,business_id uuid,name text,price numeric,duration_minutes int,is_active boolean default true);
create table public.appointments(id uuid default gen_random_uuid(),business_id uuid,employee_id uuid,customer_id uuid,service_id uuid,starts_at timestamptz, ends_at timestamptz,status text,requires_business_approval boolean,customer_note text,cancelled_by uuid);
create table public.business_hours(business_id uuid,weekday int,opens_at time,closes_at time,is_closed boolean default false);
create table public.employee_working_hours(employee_id uuid,weekday int,opens_at time,closes_at time,is_closed boolean);
create table public.business_breaks(business_id uuid,weekday int,starts_at time,ends_at time);
create table public.employee_time_off(employee_id uuid,starts_at timestamptz,ends_at timestamptz,status text);
create table public.business_customer_restrictions(customer_id uuid,business_id uuid,is_active boolean);
create table public.notifications(id uuid default gen_random_uuid(),user_id uuid,appointment_id uuid,title text,body text,created_at timestamptz default now(),read_at timestamptz, category text);
create table public.business_reviews(appointment_id uuid unique,business_id uuid,customer_id uuid,rating smallint,body text,created_at timestamptz default now());
grant select on public.appointments,public.notifications to authenticated;
grant insert on public.business_reviews to authenticated;
-- Simplified existing RPC stand-ins, with no production data or function bodies.
create function private.get_available_appointment_slots(bid uuid,eid uuid,sid uuid,d date)
returns table(slot_start timestamptz,slot_end timestamptz) language sql as $$
  select t,t+interval '30 minutes'
  from generate_series((d+time '09:00') at time zone 'Europe/Istanbul',
    (d+time '16:30') at time zone 'Europe/Istanbul',interval '30 minutes') t
  where not exists(select from public.appointments where employee_id=eid and starts_at=t)
$$;
create function private.book_appointment(bid uuid,eid uuid,sid uuid,t timestamptz,note text)
returns uuid language sql as $$
  insert into public.appointments(business_id,customer_id,employee_id,service_id,starts_at,ends_at,status)
  values(bid,auth.uid(),eid,sid,t,t+interval '30 minutes','confirmed') returning id
$$;
create function private.review_appointment_request(aid uuid,decision text)
returns void language sql as $$
  update public.appointments set status=case when decision='approve' then 'confirmed' else 'cancelled' end
    where id=aid
$$;
create function private.update_appointment_status(aid uuid,decision text)
returns void language sql as $$update public.appointments set status=decision where id=aid$$;
create function private.cancel_appointment(aid uuid)
returns void language sql as $$update public.appointments set status='cancelled' where id=aid$$;
