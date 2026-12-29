-- Disposable database only, after booking_fixture.sql. A permissive read
-- policy represents posts already visible through the original feed policy.
alter table public.profiles add column account_type text default 'customer';
create table public.feed_posts (
  id uuid primary key,
  business_id uuid references public.businesses on delete cascade,
  listed boolean not null default true
);
alter table public.feed_posts enable row level security;
grant select on public.feed_posts, public.businesses to authenticated;
create policy listed_posts on public.feed_posts for select to authenticated using (listed);
