-- Disposable PostgreSQL only, after booking/operations fixtures and migrations.
begin;
insert into public.profiles(id,full_name,is_admin,is_blocked,account_type)
select md5(n)::uuid,n,n in ('admin','blocked'),n='blocked',
       case when n='owner' then 'business_owner' else 'customer' end
  from unnest(array['admin','blocked','owner','worker','customer']) n;
insert into public.businesses(id,owner_id,name,status)
  values(md5('salon')::uuid,md5('owner')::uuid,'İpek Işık','active');
insert into public.employees(business_id,user_id,is_active)
  values(md5('salon')::uuid,md5('worker')::uuid,true),
        (md5('salon')::uuid,md5('customer')::uuid,false);
set local role anon;
do $$
begin
  begin
    perform public.salon_directory();
    assert false,'anonymous';
  exception when insufficient_privilege then null; end;
end
$$;
set local role authenticated;
do $$
declare n text; r jsonb;
begin
  foreach n in array array['owner','blocked','worker','customer'] loop
    perform set_config('request.jwt.claim.sub',md5(n),true);
    begin
      perform public.salon_directory();
      assert false,'only unblocked admins may read';
    exception when insufficient_privilege then null; end;
  end loop;
  perform set_config('request.jwt.claim.sub',md5('admin'),true);
  r := public.salon_directory();
  assert r @> '{"total":5,"blocked":1,"matches":5}'::jsonb;
  assert public.salon_directory('ipek isik')->>'matches'='2';
  assert public.salon_directory('%')->>'matches'='0';
  assert public.salon_directory('','employee')->'users'=
    '[{"name":"worker","role":"employee","blocked":false,"salons":"İpek Işık"}]'::jsonb;
  assert public.salon_directory('','business_owner')->'users'->0->>'salons'='İpek Işık';
  assert public.salon_directory('','customer')->'users'->0->>'salons'='';
  assert public.salon_directory('','admin',true)->'users'->0->>'name'='blocked';
  begin
    perform public.salon_directory('','',null,-1);
    assert false,'negative page';
  exception when invalid_parameter_value then null; end;
end
$$;
reset role;
insert into public.profiles(id,full_name)
  select md5(n::text)::uuid,'Sayfa' from generate_series(1,31) n;
set local role authenticated;
do $$
begin
  assert jsonb_array_length(public.salon_directory('Sayfa')->'users')=30;
  assert jsonb_array_length(public.salon_directory('Sayfa','',null,1)->'users')=1;
end
$$;
rollback;
