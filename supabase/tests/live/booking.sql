begin;
insert into public.profiles(id,full_name) select md5(n)::uuid,n from unnest(array['owner','worker','client','other']) n;
insert into public.businesses(id,owner_id,name,status) values(md5('salon')::uuid,md5('owner')::uuid,'Salon','active');
insert into public.employees(business_id,user_id,display_name) values(md5('salon')::uuid,md5('worker')::uuid,'Worker');
insert into public.services(id,business_id,name,duration_minutes,price) values(md5('service')::uuid,md5('salon')::uuid,'Kesim',30,500);
insert into public.business_hours(business_id,weekday,opens_at,closes_at) select md5('salon')::uuid,d,'09:00','17:00' from generate_series(0,6) d;
set local role authenticated;
do $$
declare
  bid uuid:=md5('salon')::uuid;
  sid uuid:=md5('service')::uuid;
  worker uuid:=md5('worker')::uuid;
  tomorrow date:=(now() at time zone 'Europe/Istanbul')::date+1;
  original timestamptz:=(tomorrow + time '10:00') at time zone 'Europe/Istanbul';
  aid uuid;
begin
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  assert jsonb_array_length(public.salon_staff(bid))=1;
  assert jsonb_array_length(public.salon_slots(bid,sid,worker,tomorrow))=16;
  aid:=(public.salon_book(bid,sid,worker,original,500,30,'Kesim')->>'id')::uuid;
  assert public.salon_appointments()->0->>'status'='confirmed';
  assert jsonb_array_length(public.salon_slots(bid,sid,worker,tomorrow))=15;
  perform public.salon_reschedule(aid,original+interval '1 hour');
  assert public.salon_appointments()->0->>'status'='pending';
  perform set_config('request.jwt.claim.sub',md5('other'),true);
  assert jsonb_array_length(public.salon_appointments())=0;
  assert not exists(select from public.salon_notifications);
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  update public.salon_notifications set is_read=true;
  assert found;
  assert not exists(select from public.salon_notifications where not is_read);
  perform public.salon_status(aid,'confirmed');
  assert public.salon_appointments()->0->>'status'='confirmed';
end;
$$;
reset role;
update public.appointments set starts_at=now()-interval '1 hour',ends_at=now()-interval '30 minutes';
set local role authenticated;
do $$
declare aid uuid:=(public.salon_appointments()->0->>'id')::uuid;
begin
  perform public.salon_status(aid,'completed');
  perform set_config('request.jwt.claim.sub',md5('client'),true);
  perform public.salon_review(aid,5,'Çok iyi');
  assert public.salon_reviews(md5('salon')::uuid)->0->>'rating'='5';
end;
$$;
rollback;

-- Direct writes model the existing API, which predates the Flutter adapter.
begin;
insert into public.profiles(id,full_name) select md5(n)::uuid,n from unnest(array['owner','worker','client','other']) n;
insert into public.businesses(id,owner_id,name,status) values(md5('salon')::uuid,md5('owner')::uuid,'Salon','active');
insert into public.employees(business_id,user_id,display_name)
  select md5('salon')::uuid,md5(n)::uuid,n from unnest(array['worker','other']) n;
insert into public.services(id,business_id,name,duration_minutes,price,staff_ids)
  values(md5('service')::uuid,md5('salon')::uuid,'Kesim',30,500,array[md5('worker')::uuid]);
do $$
declare
  bid uuid:=md5('salon')::uuid;
  sid uuid:=md5('service')::uuid;
  client uuid:=md5('client')::uuid;
  eid uuid:=(select id from public.employees where display_name='worker');
  other uuid:=(select id from public.employees where display_name='other');
  t timestamptz:=now()+interval '1 day';
begin
  begin
    insert into public.appointments(business_id,customer_id,employee_id,service_id,starts_at,ends_at,status)
      values(bid,client,other,sid,t,t+interval '30 minutes','confirmed');
    assert false,'unassigned specialist';
  exception when raise_exception then null; end;
  insert into public.appointments(business_id,customer_id,employee_id,service_id,starts_at,ends_at,status)
    values(bid,client,eid,sid,t,t+interval '30 minutes','confirmed');
  assert exists(select from public.appointments where booked_price=500 and booked_service_name='Kesim');
  update public.services set staff_ids=null;
  begin
    insert into public.appointments(business_id,customer_id,employee_id,service_id,starts_at,ends_at,status)
      values(bid,client,other,sid,t,t+interval '30 minutes','confirmed');
    assert false,'customer overlap across workers';
  exception when exclusion_violation then null; end;
  update public.employees set is_active=false where id=eid;
  begin
    update public.appointments set starts_at=t+interval '5 minutes';
    assert false,'inactive worker';
  exception when raise_exception then null; end;
  update public.appointments set status='cancelled';
  assert found;
end;
$$;
rollback;
