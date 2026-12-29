-- Disposable empty PostgreSQL database only. Never deploy these stand-ins.
create role anon;
create role authenticated;
create schema auth;
grant usage on schema auth to authenticated;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub',true), '')::uuid
$$;
create table public.profiles(id uuid primary key,full_name text,is_blocked bool default false,is_admin bool default false);
create table public.businesses(id uuid primary key,owner_id uuid,name text,address text,status text,is_temporarily_closed bool default false);
create table public.employees(id uuid primary key default gen_random_uuid(),business_id uuid,user_id uuid,display_name text,is_active bool default true);
