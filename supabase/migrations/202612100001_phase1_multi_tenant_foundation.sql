-- Munim-jii Phase 1: multi-tenant foundation.
-- Apply to a NEW Supabase project only after reviewing this migration.
-- Platform super-admins are provisioned by a trusted server-side process:
-- auth.users.app_metadata.role = 'super_admin'. Never trust user_metadata for roles.

create extension if not exists pgcrypto;

create type public.organization_status as enum ('active', 'suspended', 'trial');
create type public.subscription_status as enum ('trial', 'paid', 'pending', 'overdue', 'cancelled');
create type public.membership_role as enum ('owner', 'admin', 'manager', 'staff', 'accountant');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  legal_name text,
  business_type text,
  logo_url text,
  gstin text,
  email text,
  phone text,
  address jsonb not null default '{}'::jsonb,
  status public.organization_status not null default 'trial',
  subscription_status public.subscription_status not null default 'trial',
  plan_code text not null default 'starter',
  trial_ends_at timestamptz,
  subscription_ends_at timestamptz,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.organization_members (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.membership_role not null default 'staff',
  is_active boolean not null default true,
  invited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (organization_id, user_id)
);

create table public.platform_audit_logs (
  id bigint generated always as identity primary key,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  target_type text,
  target_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index organizations_created_at_idx on public.organizations(created_at desc);
create index organizations_status_idx on public.organizations(status);
create index organizations_subscription_status_idx on public.organizations(subscription_status);
create index organization_members_user_idx on public.organization_members(user_id, organization_id);
create index platform_audit_logs_created_at_idx on public.platform_audit_logs(created_at desc);

create or replace function public.set_updated_at()
returns trigger language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_set_updated_at
before update on public.profiles
for each row execute function public.set_updated_at();

create trigger organizations_set_updated_at
before update on public.organizations
for each row execute function public.set_updated_at();

-- Create a profile automatically when a user is created.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data ->> 'full_name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

revoke all on function public.handle_new_user() from public, anon, authenticated;

alter table public.profiles enable row level security;
alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.platform_audit_logs enable row level security;

-- Profiles: users can only read/update their own profile.
create policy "profile_select_own" on public.profiles
for select to authenticated
using ((select auth.uid()) = id);

create policy "profile_update_own" on public.profiles
for update to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);

-- Organizations: members see their own tenant; super-admin sees all tenants.
create policy "organization_select_member_or_platform_admin" on public.organizations
for select to authenticated
using (
  exists (
    select 1 from public.organization_members m
    where m.organization_id = organizations.id
      and m.user_id = (select auth.uid())
      and m.is_active = true
  )
  or (select auth.jwt() -> 'app_metadata' ->> 'role') = 'super_admin'
);

-- Only an owner/admin of a tenant or a platform super-admin can edit its profile.
create policy "organization_update_owner_or_platform_admin" on public.organizations
for update to authenticated
using (
  exists (
    select 1 from public.organization_members m
    where m.organization_id = organizations.id
      and m.user_id = (select auth.uid())
      and m.is_active = true
      and m.role in ('owner', 'admin')
  )
  or (select auth.jwt() -> 'app_metadata' ->> 'role') = 'super_admin'
)
with check (
  exists (
    select 1 from public.organization_members m
    where m.organization_id = organizations.id
      and m.user_id = (select auth.uid())
      and m.is_active = true
      and m.role in ('owner', 'admin')
  )
  or (select auth.jwt() -> 'app_metadata' ->> 'role') = 'super_admin'
);

-- Organization creation and membership provisioning are intentionally server-side only.
-- No authenticated INSERT policy is created for organizations or organization_members.

create policy "membership_select_self_or_platform_admin" on public.organization_members
for select to authenticated
using (
  user_id = (select auth.uid())
  or (select auth.jwt() -> 'app_metadata' ->> 'role') = 'super_admin'
);

-- Audit logs are readable only by platform super-admins.
create policy "audit_select_platform_admin" on public.platform_audit_logs
for select to authenticated
using ((select auth.jwt() -> 'app_metadata' ->> 'role') = 'super_admin');

-- Do not grant browser clients access to audit log writes.
revoke all on public.platform_audit_logs from anon, authenticated;
grant select on public.platform_audit_logs to authenticated;
grant select, update on public.profiles to authenticated;
grant select, update on public.organizations to authenticated;
grant select on public.organization_members to authenticated;

comment on table public.organizations is 'A tenant/business account on the Munim-jii SaaS platform.';
comment on table public.organization_members is 'Maps authenticated users to the business tenants they may access.';
comment on table public.platform_audit_logs is 'Platform-level audit trail; writes are server-side only.';
