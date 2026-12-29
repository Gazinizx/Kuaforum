-- Isolated database with both fixtures and the booking, operations and team migrations.
begin;
insert into public.profiles(id,full_name) select md5(n)::uuid,n
  from unnest(array['owner','employee','customer']) n;
insert into public.businesses(id,owner_id,name,status)
  values(md5('salon')::uuid,md5('owner')::uuid,'Salon','active');
insert into public.employees(business_id,user_id,display_name)
  values(md5('salon')::uuid,md5('employee')::uuid,'Employee');
insert into public.salon_services(id,business_id,name,price,minutes)
  values(md5('service')::uuid,md5('salon')::uuid,'Fön',150,20);
insert into private.salon_bookings(id,business_id,customer_id,staff_id,service_id,service_name,price,starts_at,ends_at)
  values(md5('appointment')::uuid,md5('salon')::uuid,md5('customer')::uuid,md5('employee')::uuid,
    md5('service')::uuid,'Fön',150,now()+interval '1 day',now()+interval '1 day 20 minutes');
set local role authenticated;
do $$
declare
  bid uuid := md5('salon')::uuid;
  staff uuid := md5('employee')::uuid;
  aid uuid := md5('appointment')::uuid;
  code uuid;
begin
  perform set_config('request.jwt.claim.sub',md5('employee'),true);
  begin
    perform public.salon_remove_staff(bid,staff);
    assert false,'only owner may remove employee';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  code := public.salon_invite(bid);
  begin
    perform public.salon_remove_staff(bid,md5('owner')::uuid);
    assert false,'owner cannot be removed';
  exception when insufficient_privilege then null; end;
  begin
    perform public.salon_remove_staff(bid,staff);
    assert false,'pending appointment';
  exception when sqlstate 'P0102' then null; end;
  perform public.salon_status(aid,'confirmed');
  begin
    perform public.salon_remove_staff(bid,staff);
    assert false,'confirmed appointment';
  exception when sqlstate 'P0102' then null; end;
  perform public.salon_status(aid,'cancelled');
  perform public.salon_remove_staff(bid,staff);
  assert jsonb_array_length(public.salon_staff(bid))=1;
  perform set_config('request.jwt.claim.sub',md5('employee'),true);
  begin
    perform public.salon_join(code,true);
    assert false,'old invitation must no longer work';
  exception when no_data_found then null; end;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  code := public.salon_invite(bid);
  perform set_config('request.jwt.claim.sub',md5('employee'),true);
  perform public.salon_join(code,true);
  assert jsonb_array_length(public.salon_staff(bid))=2;
end $$;
reset role;
do $$
begin
  assert (select count(*) from public.employees)=1;
  assert (select status from private.salon_bookings)='cancelled';
end $$;
rollback;
