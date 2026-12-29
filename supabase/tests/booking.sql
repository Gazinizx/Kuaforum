-- Run only on an isolated DB after booking_fixture.sql and the booking migration.
begin;
insert into public.profiles(id,full_name)
select md5(n)::uuid,n from unnest(array['owner','worker','client','another']) n;
insert into public.businesses(id,owner_id,name,status)
values(md5('salon')::uuid,md5('owner')::uuid,'Salon','active');
insert into public.employees(business_id,user_id,display_name)
values(md5('salon')::uuid,md5('worker')::uuid,'Worker');
set local role authenticated;
do $$
declare
  bid uuid := md5('salon')::uuid;
  sid uuid := md5('service')::uuid;
  worker uuid := md5('worker')::uuid;
  tomorrow date := (now() at time zone 'Europe/Istanbul')::date + 1;
  start_time timestamptz := (tomorrow + time '10:00') at time zone 'Europe/Istanbul';
  aid uuid;
begin
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  insert into public.salon_services(id,business_id,name,minutes,price) values(sid,bid,'Kesim',30,500);
  insert into public.salon_hours values(bid,extract(isodow from tomorrow),600,720)
    on conflict(business_id,weekday) do update set closes=excluded.closes;
  assert jsonb_array_length(public.salon_staff(bid))=2;
  update public.salon_services set staff_ids=array[auth.uid()] where id=sid;
  assert public.salon_slots(bid,sid,worker,tomorrow)='[]'::jsonb;
  update public.salon_services set staff_ids=array[worker] where id=sid;
  assert jsonb_array_length(public.salon_slots(bid,sid,worker,tomorrow))=7;
  perform set_config('request.jwt.claim.sub',md5('worker'),true);
  insert into public.salon_leave(business_id,staff_id,starts_at,ends_at)
    values(bid,worker,start_time+interval '1 hour',start_time+interval '2 hours');
  assert jsonb_array_length(public.salon_slots(bid,sid,worker,tomorrow))=3;
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  update public.salon_services set price=0 where id=sid;
  assert not found;
  assert not exists(select from public.salon_leave);
  begin
    perform public.salon_book(bid,sid,worker,start_time+interval '1 hour',500,30,'Kesim');
    assert false,'leave must block booking';
  exception when raise_exception then null; end;
  begin
    perform public.salon_book(bid,sid,worker,start_time,490,30,'Kesim');
    assert false,'stale price';
  exception when sqlstate 'P0101' then null; end;
  begin
    perform public.salon_book(bid,sid,worker,start_time,500,45,'Kesim');
    assert false,'stale duration';
  exception when sqlstate 'P0101' then null; end;
  aid := (public.salon_book(bid,sid,worker,start_time,500,30,'Kesim')->>'id')::uuid;
  assert public.salon_appointments()->0->>'status'='pending';
  assert jsonb_array_length(public.salon_slots(bid,sid,worker,tomorrow))=1;
  begin
    perform public.salon_status(aid,'confirmed');
    assert false,'customer cannot confirm';
  exception when raise_exception then null; end;
  begin
    perform public.salon_review(aid,4,'ok');
    assert false,'premature review';
  exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',md5('another'),true);
  assert public.salon_appointments()='[]'::jsonb;
  assert not exists(select from public.salon_notifications);
  begin
    perform public.salon_book(bid,sid,worker,start_time+interval '15 minutes',500,30,'Kesim');
    assert false,'overlap';
  exception when raise_exception then null; end;
  begin
    perform public.salon_status(aid,'cancelled');
    assert false,'unrelated customer';
  exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',md5('worker'),true);
  begin
    insert into public.salon_leave(business_id,staff_id,starts_at,ends_at)
      values(bid,worker,start_time,start_time+interval '30 minutes');
    assert false,'leave overlapping an appointment';
  exception when raise_exception then null; end;
  update public.salon_notifications set is_read=true where appointment_id=aid;
  assert found;
  perform public.salon_status(aid,'confirmed');
  begin
    perform public.salon_status(aid,'completed');
    assert false,'future completion';
  exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  perform public.salon_status(aid,'cancelled');
  assert jsonb_array_length(public.salon_slots(bid,sid,worker,tomorrow))=3;
  aid := (public.salon_book(bid,sid,worker,start_time,500,30,'Kesim')->>'id')::uuid;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  perform public.salon_status(aid,'confirmed');
  update public.salon_services set price=650, minutes=45 where id=sid;
  assert public.salon_appointments()->0->>'price'='500.00','price must remain fixed';
end;
$$;
reset role;
-- Simulate the final concurrent INSERT after two callers each checked availability.
do $$
begin
  begin
    insert into private.salon_bookings
      (business_id,customer_id,staff_id,service_id,service_name,price,starts_at,ends_at)
    select business_id,md5('another')::uuid,staff_id,service_id,service_name,price,
      starts_at+interval '15 minutes',ends_at+interval '15 minutes'
    from private.salon_bookings where status='confirmed';
    assert false,'staff overlap must fail in database';
  exception when exclusion_violation then null; end;
  begin
    insert into private.salon_bookings
      (business_id,customer_id,staff_id,service_id,service_name,price,starts_at,ends_at)
    select business_id,customer_id,md5('owner')::uuid,service_id,service_name,price,
      starts_at+interval '15 minutes',ends_at+interval '15 minutes'
    from private.salon_bookings where status='confirmed';
    assert false,'customer overlap must fail in database';
  exception when exclusion_violation then null; end;
end;
$$;
update private.salon_bookings set starts_at=now()-interval '1 hour',ends_at=now()-interval '30 minutes'
  where status='confirmed';
set local role authenticated;
do $$
declare aid uuid;
begin
  select (r->>'id')::uuid into strict aid from jsonb_array_elements(public.salon_appointments()) r
    where r->>'status'='confirmed';
  perform public.salon_status(aid,'completed');
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  perform public.salon_review(aid,5,'Teşekkürler');
  assert public.salon_reviews(md5('salon')::uuid)->0->>'rating'='5';
  begin
    perform public.salon_review(aid,4,'Tekrar');
    assert false,'duplicate review';
  exception when raise_exception then null; end;
end;
$$;
reset role;
update public.businesses set is_temporarily_closed=true;
set local role authenticated;
do $$
begin
  assert public.salon_slots(md5('salon')::uuid,md5('service')::uuid,md5('worker')::uuid,
    (now() at time zone 'Europe/Istanbul')::date+1)='[]'::jsonb;
end;
$$;
reset role;
update public.profiles set is_blocked=true where id=md5('client')::uuid;
set local role authenticated;
do $$
begin
  assert public.salon_staff(md5('salon')::uuid)='[]'::jsonb;
  assert public.salon_appointments()='[]'::jsonb;
  assert not exists(select from public.salon_notifications);
  assert not exists(select from public.salon_services);
end;
$$;
rollback;
