-- Requires booking.sql and the existing Kuaförüm profile, salon and feed schema.
create table public.salon_favorites (
 user_id uuid references public.profiles on delete cascade,
 business_id uuid references public.businesses on delete cascade,
 primary key(user_id,business_id)
);
create table public.salon_applications (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null default auth.uid() references public.profiles on delete cascade,
 name text not null check(length(btrim(name)) between 2 and 100),
 address text not null check(length(btrim(address)) between 5 and 250),
 status text not null default 'pending' check(status in ('pending','active','rejected')),
 created_at timestamptz not null default now()
);
create unique index pending_salon on public.salon_applications(owner_id) where status='pending';
create table private.salon_invites(
 token uuid primary key default gen_random_uuid(),
 business_id uuid not null references public.businesses on delete cascade,
 issuer uuid not null references public.profiles on delete cascade,
 expires_at timestamptz not null default now()+interval '24 hours'
);
create table public.salon_reports(
 id uuid primary key default gen_random_uuid(),
 reporter uuid default auth.uid() references public.profiles on delete set null,
 post_id uuid not null references public.feed_posts on delete cascade,
 reason text not null check(length(btrim(reason)) between 3 and 500),
 status text not null default 'pending' check(status in ('pending','hidden','dismissed')),
 unique(reporter,post_id)
);
create index hidden_reports on public.salon_reports(post_id) where status='hidden';
create table public.salon_discover_hidden(
 business_id uuid primary key references public.businesses on delete cascade
);
alter table public.salon_discover_hidden enable row level security;
alter table public.salon_favorites enable row level security;
alter table public.salon_applications enable row level security;
alter table public.salon_reports enable row level security;
alter table private.salon_invites enable row level security;
revoke all on public.salon_discover_hidden,public.salon_favorites,public.salon_applications,
 public.salon_reports,private.salon_invites from public,anon,authenticated;
grant select,insert,delete on public.salon_favorites to authenticated;
grant select,insert(name,address) on public.salon_applications to authenticated;
grant select,insert(post_id,reason),update(status) on public.salon_reports to authenticated;
grant select,insert,delete on public.salon_discover_hidden to authenticated;

create function private.salon_admin() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select from public.profiles where id=private.salon_user() and is_admin)
$$;
create function private.salon_applicant() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select from public.profiles where id=private.salon_user() and account_type='business_owner')
 and not exists(select from public.businesses where owner_id=auth.uid())
$$;
create function private.salon_post_visible(pid uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select not exists(select from public.salon_reports where post_id=pid and status='hidden')
$$;
create policy salon_hide_posts on public.feed_posts as restrictive for select to authenticated
 using (private.salon_post_visible(id));
create policy my_favorites on public.salon_favorites to authenticated
 using(user_id=private.salon_user()) with check(user_id=private.salon_user() and private.salon_visible(business_id));
create policy applications_read on public.salon_applications for select to authenticated
 using(owner_id=private.salon_user() or private.salon_admin());
create policy applications_send on public.salon_applications for insert to authenticated
 with check(owner_id=private.salon_user() and private.salon_applicant());
create policy reports_read on public.salon_reports for select to authenticated
 using(reporter=private.salon_user() or private.salon_admin());
create policy reports_send on public.salon_reports for insert to authenticated
 with check(reporter=private.salon_user() and exists(select from public.feed_posts where id=post_id));
create policy reports_update on public.salon_reports for update to authenticated using(private.salon_admin());
create policy discover_read on public.salon_discover_hidden for select to authenticated using(private.salon_user() is not null);
create policy discover_write on public.salon_discover_hidden to authenticated using(private.salon_admin());

create function public.salon_decide(p_id uuid,p_accept boolean) returns void
language plpgsql security definer set search_path='' as $$
declare a public.salon_applications;
begin
 if not private.salon_admin() or p_accept is null then raise exception 'Yetkisiz işlem'; end if;
 select * into strict a from public.salon_applications where id=p_id and status='pending' for update;
 if p_accept then
  if not exists(select from public.profiles where id=a.owner_id and not is_blocked and account_type='business_owner')
   or exists(select from public.businesses where owner_id=a.owner_id) then raise exception 'Başvuru uygun değil'; end if;
  insert into public.businesses(id,name,address,owner_id,status) values(gen_random_uuid(),a.name,a.address,a.owner_id,'active');
 end if;
 update public.salon_applications set status=case when p_accept then 'active' else 'rejected' end where id=p_id;
end $$;

create function public.salon_invite(p_business_id uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare code uuid;
begin
 if not (private.salon_owner(p_business_id) and private.salon_visible(p_business_id)) then raise exception 'Yetkisiz işlem'; end if;
 delete from private.salon_invites where expires_at<=now();
 insert into private.salon_invites(business_id,issuer) values(p_business_id,auth.uid()) returning token into code;
 return code;
end $$;
create function public.salon_join(p_token uuid,p_accept boolean) returns text
language plpgsql security definer set search_path='' as $$
declare b public.businesses; u public.profiles;
begin
 select * into strict u from public.profiles where id=private.salon_user() and account_type='customer' and not is_admin for update;
 select s.* into strict b from public.businesses s join private.salon_invites i on s.id=i.business_id and i.issuer=s.owner_id
  where exists(select from public.profiles owner_profile where owner_profile.id=i.issuer and not owner_profile.is_blocked) and i.token=p_token and i.expires_at>now() and s.status='active' for update of i;
 if p_accept then
  if exists(select from public.employees where user_id=u.id and is_active) then raise exception 'Aktif çalışan'; end if;
  delete from private.salon_invites where token=p_token;
  update public.employees set is_active=true,display_name=coalesce(nullif(u.full_name,''),'Uzman') where user_id=u.id and business_id=b.id;
  if not found then
   insert into public.employees(id,business_id,user_id,display_name,is_active)
    values(gen_random_uuid(),b.id,u.id,coalesce(nullif(u.full_name,''),'Uzman'),true);
  end if;
 end if;
 return b.name;
end $$;
create function public.salon_profile(p_name text) returns void
language plpgsql security definer set search_path='' as $$
begin
 if private.salon_user() is null or p_name is null or length(btrim(p_name)) not between 2 and 80 then raise exception 'Geçersiz ad'; end if;
 update public.profiles set full_name=btrim(p_name) where id=auth.uid();
 update public.employees set display_name=btrim(p_name) where user_id=auth.uid() and is_active;
end $$;
revoke all on function public.salon_decide(uuid,boolean),public.salon_invite(uuid),public.salon_join(uuid,boolean),
 public.salon_profile(text),private.salon_admin(),private.salon_applicant(),private.salon_post_visible(uuid) from public,anon;
grant execute on function public.salon_decide(uuid,boolean),public.salon_invite(uuid),public.salon_join(uuid,boolean),
 public.salon_profile(text),private.salon_admin(),private.salon_applicant(),private.salon_post_visible(uuid) to authenticated;
