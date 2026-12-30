-- Read-only smoke check runs under each profile's authenticated role.
-- Return totals only. No appointment, message or profile bodies are returned.
begin read only;
select set_config('test.salon_ids',(select jsonb_agg(id)::text from public.profiles where not is_blocked),true) is not null as ready;
set local role authenticated;
do $$
declare u text; b record; n int; t uuid;
begin
 for u in select jsonb_array_elements_text(current_setting('test.salon_ids')::jsonb) loop
  perform set_config('request.jwt.claim.sub',u,true);
  perform public.get_my_account_status();
  perform public.salon_reschedule_slots((a->>'id')::uuid,(now() at time zone 'Europe/Istanbul')::date+1)
    from jsonb_array_elements(public.salon_appointments()) a;
  perform count(*) from public.salon_notifications;
  perform count(*) from public.salon_favorites;
  perform count(*) from public.salon_inbox();
  if exists(select from public.salon_inbox() i where not exists(
    select from public.conversation_participants p where p.conversation_id=i.id and p.user_id=auth.uid()))
  then raise exception 'Nonparticipant chat'; end if;
  perform public.get_discover_featured_businesses();
  perform count(*) from public.feed_posts;
  if private.is_admin() then
    perform public.salon_directory();
    perform public.admin_list_businesses();
    perform public.admin_list_discover_businesses();
    perform count(*) from public.feed_reports;
  end if;
  for b in select id from public.businesses where status='active' loop
    perform public.salon_reviews(b.id);
    t:=(public.salon_staff(b.id)->0->>'id')::uuid;
    perform count(*) from public.business_hours where business_id=b.id;
    perform count(*) from public.employee_time_off;
    perform public.salon_slots(b.id,s.id,t,((now() at time zone 'Europe/Istanbul')::date+1))
        from public.services s where s.business_id=b.id and s.is_active and t is not null;
  end loop;
 end loop;
end $$;
select jsonb_array_length(current_setting('test.salon_ids')::jsonb) as accounts_checked;
rollback;
