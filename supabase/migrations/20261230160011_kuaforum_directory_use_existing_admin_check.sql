-- Read-only administration. IDs stay server-side for stable ordering.
create or replace function public.salon_directory(
  p_search text default '',
  p_role text default '',
  p_blocked boolean default null,
  p_page integer default 0
) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
  term text;
begin
  if private.is_admin() is not true then
    raise insufficient_privilege using message='Yönetici yetkisi gerekli.';
  end if;
  if p_search is null or length(p_search)>100 or p_role is null or
     p_role not in ('','admin','business_owner','employee','customer') or
     p_page is null or p_page<0 then
    raise invalid_parameter_value;
  end if;
  term := lower(translate(btrim(p_search),'İIıŞşÇçÖöÜüĞğ','iiissccoouugg'));
  return (
    with teams as (
      select owner_id as uid, name as salon, false as employee from public.businesses
      union all
      select e.user_id, b.name, true from public.employees e
        join public.businesses b on b.id=e.business_id where e.is_active
    ), links as (
      select uid, bool_or(employee) as employee,
        string_agg(distinct salon, ', ' order by salon) as salons
      from teams group by uid
    ), directory as (
      select p.id, coalesce(nullif(btrim(p.full_name),''),'İsimsiz kullanıcı') as name,
        coalesce(p.is_blocked,false) as blocked, coalesce(l.salons,'') as salons,
        case when p.is_admin then 'admin'
             when l.employee and p.account_type<>'business_owner' then 'employee'
             when p.account_type='business_owner' then 'business_owner'
             else 'customer' end as role
      from public.profiles p left join links l on l.uid=p.id
    ), filtered as (
      select * from directory d
        where (p_role='' or d.role=p_role)
          and (p_blocked is null or d.blocked=p_blocked)
          and strpos(lower(translate(d.name||' '||d.salons,'İIıŞşÇçÖöÜüĞğ','iiissccoouugg')),term)>0
    ), page_rows as (
      select * from filtered order by name,id limit 30 offset p_page::bigint*30
    )
    select jsonb_build_object(
      'total',(select count(*) from directory),
      'blocked',(select count(*) from directory where blocked),
      'matches',(select count(*) from filtered),
      'users',coalesce((select jsonb_agg(jsonb_build_object(
        'name',name,'role',role,'blocked',blocked,'salons',salons
      ) order by name,id) from page_rows),'[]'::jsonb)
    )
  );
end
$$;
revoke all on function public.salon_directory(text,text,boolean,integer) from public,anon;
grant execute on function public.salon_directory(text,text,boolean,integer) to authenticated;
