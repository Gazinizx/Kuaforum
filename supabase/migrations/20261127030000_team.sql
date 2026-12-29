-- Preserve the existing employee identity and historical appointments.
create function public.salon_remove_staff(p_business_id uuid, p_staff_id uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not private.salon_owner(p_business_id) or p_staff_id is null or p_staff_id=auth.uid() then
    raise exception 'Yetkisiz işlem' using errcode='42501';
  end if;
  -- Take the same lock as booking before checking the calendar.
  perform pg_advisory_xact_lock(hashtextextended(p_staff_id::text,0));
  perform from public.businesses where id=p_business_id and owner_id=private.salon_user()
    and status='active' for update;
  if not found then
    raise exception 'Yetkisiz işlem' using errcode='42501';
  end if;
  if exists(select from private.salon_bookings where business_id=p_business_id
    and staff_id=p_staff_id and status in ('pending','confirmed') and ends_at>now()) then
    raise exception 'Çalışanın açık randevuları var.' using errcode='P0102';
  end if;
  -- Invite codes are not tied to a recipient. Revoke all outstanding codes for
  -- this salon so the old crew member can only return with a new invitation.
  delete from private.salon_invites where business_id=p_business_id;
  update public.employees set is_active=false
    where business_id=p_business_id and user_id=p_staff_id and is_active;
  if not found then
    raise exception 'Çalışan bulunamadı.' using errcode='P0002';
  end if;
end $$;
revoke all on function public.salon_remove_staff(uuid,uuid) from public,anon;
grant execute on function public.salon_remove_staff(uuid,uuid) to authenticated;
