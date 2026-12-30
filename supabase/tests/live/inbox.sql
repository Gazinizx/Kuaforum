begin;
insert into public.profiles(id,full_name) select md5(n)::uuid,n from unnest(array['Ali','Banu','Can']) n;
insert into public.businesses(id,name,owner_id,status) values(md5('shop')::uuid,'Salon',md5('Banu')::uuid,'active');
insert into public.conversations(id) values(md5('direct')::uuid);
insert into public.conversations(id,business_id,customer_id) values(md5('salon')::uuid,md5('shop')::uuid,md5('Ali')::uuid);
insert into public.conversation_participants
 select md5(c)::uuid,md5(n)::uuid,case when n='Banu' and c='salon' then md5('shop')::uuid end
 from unnest(array['Ali','Banu']) n cross join unnest(array['direct','salon']) c;
insert into public.messages(id,conversation_id,body) values(md5('hidden')::uuid,md5('direct')::uuid,'hidden');
insert into public.message_hidden_for_me values(md5('Ali')::uuid,md5('hidden')::uuid);
set local role authenticated;
do $$
begin
 perform set_config('request.jwt.claim.sub',md5('Ali'),true);
 assert (select count(*) from public.salon_inbox())=2;
 assert (select peer_name='Banu' and last_message<>'hidden' from public.salon_inbox() where id=md5('direct')::uuid);
 assert (select peer_name='Salon' from public.salon_inbox() where id=md5('salon')::uuid);
 insert into public.salon_favorites values(auth.uid(),md5('shop')::uuid);
 perform set_config('request.jwt.claim.sub',md5('Can'),true);
 assert not exists(select from public.salon_inbox());
 assert not exists(select from public.salon_favorites);
end $$;
rollback;
