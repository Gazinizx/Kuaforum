-- Disposable DB only. Run after both fixtures and the booking + operations migrations.
begin;
insert into public.profiles(id,full_name,account_type,is_admin,is_blocked)
select md5(n)::uuid,n,case when n='owner' then 'business_owner' else 'customer' end,
  n='admin',n='blocked' from unnest(array['owner','admin','customer','other','blocked']) n;
set local role anon;
do $$
begin
  begin
    perform public.salon_profile('Deneme');
    assert false,'anonymous profile edit';
  exception when insufficient_privilege then null; end;
end;
$$;
set local role authenticated;
do $$
declare aid uuid; bid uuid; code uuid; next_code uuid;
begin
  perform set_config('request.jwt.claim.sub',md5('customer'),true);
  begin
    insert into public.salon_applications(name,address) values('Salon','Kayseri');
    assert false,'customer application';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  insert into public.salon_applications(name,address) values('Salon','Kayseri') returning id into aid;
  begin
    insert into public.salon_applications(name,address) values('Another','Ankara');
    assert false,'multiple pending applications';
  exception when unique_violation then null; end;
  begin
    perform public.salon_decide(aid,true);
    assert false,'owner self approval';
  exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',md5('other'),true);
  assert not exists(select from public.salon_applications);
  perform set_config('request.jwt.claim.sub',md5('admin'),true);
  assert exists(select from public.salon_applications where id=aid and status='pending');
  perform public.salon_decide(aid,false);
  assert not exists(select from public.businesses);
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  assert exists(select from public.salon_applications where id=aid and status='rejected');
  insert into public.salon_applications(name,address) values('Salon','Kayseri') returning id into aid;
  perform set_config('request.jwt.claim.sub',md5('admin'),true);
  perform public.salon_decide(aid,true);
  select id into strict bid from public.businesses where status='active' and owner_id=md5('owner')::uuid;
  begin
    perform public.salon_decide(aid,false);
    assert false,'final decision is immutable';
  exception when no_data_found then null; end;
  perform set_config('request.jwt.claim.sub',md5('owner'),true);
  begin
    insert into public.salon_applications(name,address) values('Another','Ankara');
    assert false,'owner already has salon';
  exception when insufficient_privilege then null; end;
  code := public.salon_invite(bid);
  next_code := public.salon_invite(bid);
  perform set_config('request.jwt.claim.sub',md5('customer'),true);
  begin
    perform public.salon_invite(bid);
    assert false,'only owner issues invites';
  exception when raise_exception then null; end;
  begin
    perform from private.salon_invites;
    assert false,'invites private';
  exception when insufficient_privilege then null; end;
  assert public.salon_join(code,false)='Salon';
  assert jsonb_array_length(public.salon_staff(bid))=1;
  assert public.salon_join(code,true)='Salon';
  assert jsonb_array_length(public.salon_staff(bid))=2;
  begin
    perform public.salon_join(next_code,true);
    assert false,'active worker second invite';
  exception when raise_exception then null; end;
  begin
    perform public.salon_profile(' ');
    assert false,'blank display name';
  exception when raise_exception then null; end;
  perform public.salon_profile('  Ayşe  ');
  assert public.salon_staff(bid) @> jsonb_build_array(jsonb_build_object('id',auth.uid(),'name','Ayşe'));
  perform set_config('request.jwt.claim.sub',md5('other'),true);
  begin
    perform public.salon_join(code,true);
    assert false,'reused token';
  exception when no_data_found then null; end;
  insert into public.salon_favorites(user_id,business_id) values(auth.uid(),bid);
  assert exists(select from public.salon_favorites);
  begin
    insert into public.salon_favorites(user_id,business_id) values(md5('customer')::uuid,bid);
    assert false,'favorite on behalf of another user';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claim.sub',md5('customer'),true);
  assert not exists(select from public.salon_favorites);
  delete from public.salon_favorites;
  assert not found;
  perform set_config('request.jwt.claim.sub',md5('other'),true);
  delete from public.salon_favorites where business_id=bid;
  assert found;
end;
$$;
reset role;
update private.salon_invites set expires_at=now()-interval '1 minute';
insert into public.feed_posts(id,business_id,listed)
select md5(n)::uuid,b.id,n='listed' from public.businesses b cross join unnest(array['listed','draft']) n;
select set_config('test.expired',(select token::text from private.salon_invites),true);
set local role authenticated;
do $$
declare bid uuid; pid uuid := md5('listed')::uuid; rid uuid;
begin
  select id into strict bid from public.businesses;
  perform set_config('request.jwt.claim.sub',md5('other'),true);
  begin
    perform public.salon_join(current_setting('test.expired')::uuid,true);
    assert false,'expired invite';
  exception when no_data_found then null; end;
  begin
    insert into public.salon_discover_hidden(business_id) values(bid);
    assert false,'non-admin changed discovery';
  exception when insufficient_privilege then null; end;
  assert (select count(*) from public.feed_posts)=1;
  begin
    insert into public.salon_reports(post_id,reason) values(md5('draft')::uuid,'Gizli');
    assert false,'cannot report invisible posts';
  exception when insufficient_privilege then null; end;
  insert into public.salon_reports(post_id,reason) values(pid,'Spam') returning id into rid;
  assert exists(select from public.salon_reports where id=rid and status='pending');
  update public.salon_reports set status='hidden' where id=rid;
  assert not found;
  perform set_config('request.jwt.claim.sub',md5('customer'),true);
  assert not exists(select from public.salon_reports);
  perform set_config('request.jwt.claim.sub',md5('admin'),true);
  update public.salon_reports set status='hidden' where id=rid;
  assert found;
  insert into public.salon_discover_hidden(business_id) values(bid);
  perform set_config('request.jwt.claim.sub',md5('customer'),true);
  assert not exists(select from public.feed_posts);
  assert exists(select from public.salon_discover_hidden where business_id=bid);
  delete from public.salon_discover_hidden where business_id=bid;
  assert not found;
  perform set_config('request.jwt.claim.sub',md5('blocked'),true);
  assert not exists(select from public.salon_discover_hidden);
  begin
    perform public.salon_profile('Blocked');
    assert false,'blocked profile edit';
  exception when raise_exception then null; end;
  perform set_config('request.jwt.claim.sub',md5('admin'),true);
  update public.salon_reports set status='dismissed' where id=rid;
  assert found;
  delete from public.salon_discover_hidden where business_id=bid;
  assert found;
  perform set_config('request.jwt.claim.sub',md5('customer'),true);
  assert (select count(*) from public.feed_posts)=1;
  assert not exists(select from public.salon_discover_hidden);
end;
$$;
rollback;
