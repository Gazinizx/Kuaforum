-- Only the active salon's unblocked owner can modify its public contact data.
create function public.salon_edit_details(p_business_id uuid, p_name text, p_address text)
returns void language plpgsql security definer set search_path='' as $$
begin
  p_name := btrim(p_name, E' \n\r\t');
  p_address := btrim(p_address, E' \n\r\t');
  if p_name is null or length(p_name) not between 2 and 100 or
     p_address is null or length(p_address) not between 5 and 250 then
    raise exception 'Salon adını ve adresi kontrol edin.' using errcode='22023';
  end if;
  update public.businesses
    set name=p_name, address=p_address
    where id=p_business_id and owner_id=private.salon_user() and status='active';
  if not found then
    raise exception 'Bu salonu düzenleme yetkiniz yok.' using errcode='42501';
  end if;
end;
$$;
revoke all on function public.salon_edit_details(uuid,text,text) from public, anon;
grant execute on function public.salon_edit_details(uuid,text,text) to authenticated;
