-- Run only against the disposable booking fixture and migrations.
begin;
insert into public.profiles(id,full_name)
  select md5(n)::uuid,n from unnest(array['owner','worker']) n;
insert into public.businesses(id,owner_id,name,status)
  values(md5('salon')::uuid,md5('owner')::uuid,'Salon','active'),
        (md5('inactive')::uuid,md5('owner')::uuid,'Kapalı','inactive');
insert into public.employees(business_id,user_id,display_name)
  values(md5('salon')::uuid,md5('worker')::uuid,'Worker');
set local role authenticated;
do $$
declare
  bid uuid := md5('salon')::uuid;
begin
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  perform public.salon_edit_details(bid,'  Salon A ',' Cadde 1  ');
  begin
    perform public.salon_edit_details(bid, 'A', 'Cadde 2');
    assert false, 'short name';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.salon_edit_details(md5('inactive')::uuid,'Salon B','Cadde 2');
    assert false, 'inactive salon';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',md5('worker'),true);
  begin
    perform public.salon_edit_details(bid,'Salon B','Cadde 2');
    assert false, 'employee cannot change salon details';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
do $$
begin
  assert exists (select from public.businesses where id=md5('salon')::uuid
    and name='Salon A' and address='Cadde 1' and status='active' and owner_id=md5('owner')::uuid);
end $$;
rollback;
