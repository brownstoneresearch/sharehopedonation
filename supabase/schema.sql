-- ShareHope Supabase production schema
-- Run in Supabase SQL Editor on a new project.
create extension if not exists pgcrypto;
create extension if not exists citext;

create type public.app_role as enum ('donor','staff','admin');
create type public.donation_status as enum ('initiated','pending','processing','completed','failed','refunded','cancelled');
create type public.payment_method as enum ('card','paypal','bank_transfer','bitcoin','usdt');
create type public.recurring_interval as enum ('monthly','quarterly','yearly');

create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 email citext,
 full_name text not null default '',
 bio text not null default '',
 phone text,
 location text,
 avatar_url text,
 preferred_currency char(3) not null default 'USD',
 email_updates boolean not null default true,
 anonymous_default boolean not null default false,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.user_roles (
 user_id uuid not null references auth.users(id) on delete cascade,
 role public.app_role not null default 'donor',
 created_at timestamptz not null default now(),
 primary key(user_id,role)
);
create table public.causes (
 id uuid primary key default gen_random_uuid(),
 slug text unique not null,
 title text not null,
 summary text,
 description text,
 region text,
 image_url text,
 goal_amount numeric(14,2) not null check(goal_amount>0),
 raised_amount numeric(14,2) not null default 0 check(raised_amount>=0),
 currency char(3) not null default 'USD',
 priority smallint not null default 0,
 is_featured boolean not null default false,
 is_active boolean not null default true,
 starts_at timestamptz,
 ends_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.donations (
 id uuid primary key default gen_random_uuid(),
 reference text unique not null default ('SH-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,12))),
 donor_id uuid references auth.users(id) on delete set null,
 cause_id uuid references public.causes(id) on delete set null,
 cause_name text not null default 'General Relief Fund',
 amount numeric(14,2) not null check(amount>0),
 currency char(3) not null default 'USD',
 payment_method public.payment_method not null,
 status public.donation_status not null default 'initiated',
 provider text,
 provider_reference text,
 transaction_hash text,
 is_anonymous boolean not null default false,
 donor_email citext,
 donor_name text,
 message text,
 metadata jsonb not null default '{}'::jsonb,
 paid_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.recurring_donations (
 id uuid primary key default gen_random_uuid(),
 donor_id uuid not null references auth.users(id) on delete cascade,
 cause_id uuid references public.causes(id) on delete set null,
 amount numeric(14,2) not null check(amount>0),
 currency char(3) not null default 'USD',
 interval public.recurring_interval not null default 'monthly',
 payment_method public.payment_method not null,
 provider_subscription_id text unique,
 status text not null default 'active' check(status in('active','paused','cancelled','past_due')),
 next_charge_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create table public.payment_transactions (
 id uuid primary key default gen_random_uuid(),
 donation_id uuid not null references public.donations(id) on delete cascade,
 provider text not null,
 provider_event_id text unique,
 event_type text,
 amount numeric(14,2),
 currency char(3),
 status text,
 raw_payload jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);
create table public.receipts (
 id uuid primary key default gen_random_uuid(),
 donation_id uuid unique not null references public.donations(id) on delete cascade,
 donor_id uuid references auth.users(id) on delete set null,
 receipt_number text unique not null default ('RCP-'||to_char(now(),'YYYYMM')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,8))),
 storage_path text,
 issued_at timestamptz not null default now()
);
create table public.notifications (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references auth.users(id) on delete cascade,
 title text not null,
 body text not null,
 type text not null default 'info',
 read_at timestamptz,
 created_at timestamptz not null default now()
);
create table public.favorites (
 user_id uuid not null references auth.users(id) on delete cascade,
 cause_id uuid not null references public.causes(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(user_id,cause_id)
);
create table public.audit_logs (
 id bigint generated always as identity primary key,
 actor_id uuid references auth.users(id) on delete set null,
 action text not null,
 entity_type text not null,
 entity_id text,
 details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);

create index donations_donor_created_idx on public.donations(donor_id,created_at desc);
create index donations_status_created_idx on public.donations(status,created_at desc);
create index donations_cause_status_idx on public.donations(cause_id,status);
create index recurring_donor_status_idx on public.recurring_donations(donor_id,status);
create index notifications_user_unread_idx on public.notifications(user_id,read_at,created_at desc);
create index causes_active_priority_idx on public.causes(is_active,priority desc);

create or replace function public.set_updated_at() returns trigger language plpgsql set search_path='' as $$begin new.updated_at=now();return new;end$$;
create trigger profiles_updated before update on public.profiles for each row execute function public.set_updated_at();
create trigger causes_updated before update on public.causes for each row execute function public.set_updated_at();
create trigger donations_updated before update on public.donations for each row execute function public.set_updated_at();
create trigger recurring_updated before update on public.recurring_donations for each row execute function public.set_updated_at();

create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,email,full_name,location) values(new.id,new.email,coalesce(new.raw_user_meta_data->>'full_name',''),new.raw_user_meta_data->>'location');
 insert into public.user_roles(user_id,role) values(new.id,'donor');
 return new;
end$$;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

create or replace function public.has_role(requested public.app_role) returns boolean language sql stable security definer set search_path='' as $$select exists(select 1 from public.user_roles where user_id=(select auth.uid()) and role=requested)$$;
revoke all on function public.has_role(public.app_role) from public; grant execute on function public.has_role(public.app_role) to authenticated;

create or replace function public.sync_cause_total() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if coalesce(new.cause_id,old.cause_id) is not null then
  update public.causes c set raised_amount=coalesce((select sum(amount) from public.donations d where d.cause_id=c.id and d.status='completed'),0) where c.id=coalesce(new.cause_id,old.cause_id);
 end if; if tg_op='DELETE' then return old; else return new; end if;
end$$;
create trigger donation_total_sync after insert or update of status,amount,cause_id or delete on public.donations for each row execute function public.sync_cause_total();

create or replace function public.create_receipt_after_payment() returns trigger language plpgsql security definer set search_path='' as $$
begin if new.status='completed' and old.status is distinct from 'completed' then insert into public.receipts(donation_id,donor_id) values(new.id,new.donor_id) on conflict(donation_id) do nothing; end if; return new; end$$;
create trigger receipt_after_payment after update of status on public.donations for each row execute function public.create_receipt_after_payment();

create or replace function public.get_my_dashboard_summary() returns jsonb language sql stable security invoker set search_path='' as $$
 select jsonb_build_object(
 'total_donated',coalesce(sum(amount) filter(where status='completed'),0),
 'donation_count',count(*),
 'completed_count',count(*) filter(where status='completed'),
 'active_recurring',(select count(*) from public.recurring_donations r where r.donor_id=(select auth.uid()) and r.status='active'),
 'last_donation_at',max(created_at)
 ) from public.donations where donor_id=(select auth.uid());
$$;
grant execute on function public.get_my_dashboard_summary() to authenticated;

alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.causes enable row level security;
alter table public.donations enable row level security;
alter table public.recurring_donations enable row level security;
alter table public.payment_transactions enable row level security;
alter table public.receipts enable row level security;
alter table public.notifications enable row level security;
alter table public.favorites enable row level security;
alter table public.audit_logs enable row level security;

create policy profiles_select_own on public.profiles for select to authenticated using(id=(select auth.uid()) or public.has_role('admin'));
create policy profiles_update_own on public.profiles for update to authenticated using(id=(select auth.uid())) with check(id=(select auth.uid()));
create policy roles_select_own on public.user_roles for select to authenticated using(user_id=(select auth.uid()) or public.has_role('admin'));
create policy causes_public_read on public.causes for select to anon,authenticated using(is_active or public.has_role('admin'));
create policy causes_admin_all on public.causes for all to authenticated using(public.has_role('admin')) with check(public.has_role('admin'));
create policy donations_insert on public.donations for insert to anon,authenticated with check(donor_id is null or donor_id=(select auth.uid()));
create policy donations_select_own on public.donations for select to authenticated using(donor_id=(select auth.uid()) or public.has_role('admin'));
create policy donations_admin_update on public.donations for update to authenticated using(public.has_role('admin')) with check(public.has_role('admin'));
create policy recurring_own_all on public.recurring_donations for all to authenticated using(donor_id=(select auth.uid())) with check(donor_id=(select auth.uid()));
create policy transactions_admin_read on public.payment_transactions for select to authenticated using(public.has_role('admin'));
create policy receipts_own_read on public.receipts for select to authenticated using(donor_id=(select auth.uid()) or public.has_role('admin'));
create policy notifications_own_all on public.notifications for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy favorites_own_all on public.favorites for all to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy audit_admin_read on public.audit_logs for select to authenticated using(public.has_role('admin'));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
 ('avatars','avatars',true,2097152,array['image/jpeg','image/png','image/webp']),
 ('receipts','receipts',false,5242880,array['application/pdf','text/plain'])
on conflict(id) do nothing;
create policy avatar_public_read on storage.objects for select to public using(bucket_id='avatars');
create policy avatar_owner_insert on storage.objects for insert to authenticated with check(bucket_id='avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy avatar_owner_update on storage.objects for update to authenticated using(bucket_id='avatars' and owner_id=(select auth.uid()::text));
create policy receipt_owner_read on storage.objects for select to authenticated using(bucket_id='receipts' and (storage.foldername(name))[1]=(select auth.uid())::text);

insert into public.causes(slug,title,summary,region,image_url,goal_amount,priority,is_featured) values
('emergency-food','Emergency Food Response','Rapid food assistance for families displaced by conflict and disaster.','Global','https://images.unsplash.com/photo-1488521787991-ed7bbaae773c?auto=format&fit=crop&w=1200&q=80',250000,100,true),
('clean-water','Clean Water Access','Safe water systems, hygiene kits and community wells.','Africa','https://images.unsplash.com/photo-1542810634-71277d95dcbb?auto=format&fit=crop&w=1200&q=80',180000,80,true),
('children-education','Learning Without Borders','School materials and safe learning spaces for displaced children.','Global','https://images.unsplash.com/photo-1509062522246-3755977927d7?auto=format&fit=crop&w=1200&q=80',120000,60,false)
on conflict(slug) do nothing;
