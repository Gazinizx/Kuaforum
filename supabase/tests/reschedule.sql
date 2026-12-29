-- Disposable database after booking_fixture, booking and reschedule migrations.
begin;
insert into public.profiles(id,full_name)
select md5(n)::uuid,n from unnest(array['owner','worker','client','another']) n;
insert into public.businesses(id,owner_id,name,status)
values(md5('salon')::uuid,md5('owner')::uuid,'Salon','active');
insert into public.employees(business_id,user_id,display_name)
values(md5('salon')::uuid,md5('worker')::uuid,'Worker');
insert into public.salon_services(id,business_id,name,minutes,price)
values(md5('service')::uuid,md5('salon')::uuid,'Kesim',30,500);
insert into public.salon_hours
select md5('salon')::uuid,d,600,720 from generate_series(1,7) d;
set local role authenticated;
do $$
declare
  bid uuid := md5('salon')::uuid;
  sid uuid := md5('service')::uuid;
  worker uuid := md5('worker')::uuid;
  tomorrow date := (now() at time zone 'Europe/Istanbul')::date + 1;
  original timestamptz := (tomorrow + time '10:00') at time zone 'Europe/Istanbul';
  desired timestamptz := original + interval '1 hour';
  occupied timestamptz := original + interval '30 minutes';
  aid uuid;
  state jsonb;
begin
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  aid := (public.salon_book(bid,sid,worker,original,500,30,'Kesim')->>'id')::uuid;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  perform public.salon_status(aid,'confirmed');
  begin
    perform public.salon_reschedule(aid,desired);
    assert false,'owner cannot move a customer appointment';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',md5('another'),true);
  perform public.salon_book(bid,sid,worker,occupied,500,30,'Kesim');
  begin
    perform public.salon_reschedule(aid,desired);
    assert false,'other customer';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  begin
    perform public.salon_reschedule(aid,occupied);
    assert false,'other appointment';
  exception when raise_exception then null; end;
  begin
    perform public.salon_reschedule(aid,original+interval '15 minutes');
    assert false,'overlaps current appointment';
  exception when raise_exception then null; end;
  begin
    perform public.salon_reschedule(aid,original-interval '15 minutes');
    assert false,'outside hours';
  exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  update public.salon_services set price=550 where id=sid;
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  begin
    perform public.salon_reschedule(aid,desired);
    assert false,'price change';
  exception when sqlstate 'P0101' then null; end;
  state := public.salon_appointments()->0;
  assert state->>'status'='confirmed' and (state->>'starts_at')::timestamptz=original;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  update public.salon_services set price=500 where id=sid;
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  assert public.salon_slots(bid,sid,worker,tomorrow) @> jsonb_build_array(desired);
  assert public.salon_reschedule(aid,desired)=jsonb_build_object('id',aid);
  assert jsonb_array_length(public.salon_appointments())=1;
  state := public.salon_appointments()->0;
  assert state->>'status'='pending' and (state->>'starts_at')::timestamptz=desired;
  assert (state->>'ends_at')::timestamptz=desired+interval '30 minutes';
  assert public.salon_slots(bid,sid,worker,tomorrow) @> jsonb_build_array(original);
  perform set_config('request.jwt.claim.sub',md5('worker'),true);
  assert exists(select from public.salon_notifications where appointment_id=aid
    and body like '%11:00%önceki:%10:00%');
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  perform public.salon_reschedule(aid,desired+interval '1 day');
  perform public.salon_status(aid,'cancelled');
  begin
    perform public.salon_reschedule(aid,desired);
    assert false,'cancelled appointment';
  exception when insufficient_privilege then null; end;
end;
$$;
reset role;
update private.salon_bookings set starts_at=now()-interval '1 hour',ends_at=now()-interval '30 minutes'
  where status='pending';
set local role authenticated;
do $$
begin
  perform set_config('request.jwt.claim.sub',md5('another'),true);
  begin
    perform public.salon_reschedule((public.salon_appointments()->0->>'id')::uuid,
      (((now() at time zone 'Europe/Istanbul')::date+1)+time '10:30') at time zone 'Europe/Istanbul');
    assert false,'elapsed appointment';
  exception when insufficient_privilege then null; end;
end;
$$;
rollback;
