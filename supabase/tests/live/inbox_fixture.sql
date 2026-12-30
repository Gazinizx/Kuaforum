-- Test-only additions for the disposable database, never deploy.
create table public.conversations(id uuid primary key, customer_id uuid,business_id uuid,sender_business_id uuid,employee_id uuid,updated_at timestamptz default now());
create table public.conversation_participants(conversation_id uuid,user_id uuid,business_id uuid);
create table public.messages(id uuid default gen_random_uuid(),conversation_id uuid,body text,created_at timestamptz default now());
create table public.message_hidden_for_me(user_id uuid,message_id uuid);
create view public.public_profiles as select id,full_name from public.profiles;
create table public.employee_invites(employee_id uuid,invite_code text,claimed_at timestamptz,expires_at timestamptz);
create table public.feed_reports(id uuid,post_id uuid,status text);
grant select on public.conversations,public.conversation_participants,public.messages,public.message_hidden_for_me,public.public_profiles to authenticated;
