-- Munim-jii: per-organization feature entitlements.
create table if not exists public.module_catalog (
  module_key text primary key,
  name text not null,
  description text not null default '',
  category text not null default 'core',
  sort_order integer not null default 0,
  is_core boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.organization_module_permissions (
  organization_id uuid not null references public.organizations(id) on delete cascade,
  module_key text not null references public.module_catalog(module_key) on delete restrict,
  is_enabled boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id) on delete set null,
  primary key (organization_id, module_key)
);

insert into public.module_catalog(module_key,name,description,category,sort_order,is_core) values
 ('billing_invoices','Billing & Invoices','Create, manage and share sales invoices.','sales',10,true),
 ('inventory_management','Inventory Management','Products, stock levels and stock movements.','inventory',20,true),
 ('purchase_management','Purchase Management','Purchase bills, orders and purchase returns.','purchases',30,false),
 ('accounting','Accounting','Ledgers, cash, bank, income and expenses.','finance',40,false),
 ('gst_reports','GST Reports','GST registers, summaries and filing-ready exports.','compliance',50,false),
 ('customer_management','Customer Management','Customer profiles, balances and history.','sales',60,false),
 ('supplier_management','Supplier Management','Supplier profiles, balances and history.','purchases',70,false),
 ('ai_assistant','AI Assistant','AI-powered business questions and summaries.','intelligence',80,false),
 ('advanced_analytics','Advanced Analytics','Advanced trends, forecasts and performance reports.','intelligence',90,false),
 ('employee_management','Employee Management','Staff accounts, roles and access.','administration',100,false),
 ('multi_warehouse','Multi-Warehouse','Manage multiple storage locations.','inventory',110,false),
 ('barcode_management','Barcode Management','Barcode labels and scan-based workflows.','inventory',120,false)
on conflict (module_key) do update set name=excluded.name,description=excluded.description,category=excluded.category,sort_order=excluded.sort_order,is_core=excluded.is_core;

create or replace function public.seed_organization_modules()
returns trigger language plpgsql set search_path = '' as $$
begin
  insert into public.organization_module_permissions(organization_id,module_key,is_enabled)
  select new.id,module_key,true from public.module_catalog
  on conflict(organization_id,module_key) do nothing;
  return new;
end;
$$;
drop trigger if exists on_organization_created_seed_modules on public.organizations;
create trigger on_organization_created_seed_modules after insert on public.organizations
for each row execute function public.seed_organization_modules();

insert into public.organization_module_permissions(organization_id,module_key,is_enabled)
select o.id,c.module_key,true from public.organizations o cross join public.module_catalog c
on conflict(organization_id,module_key) do nothing;

create or replace function public.has_org_module(p_organization_id uuid,p_module_key text)
returns boolean language sql stable security invoker set search_path = public as $$
  select (select auth.uid()) is not null and exists (
    select 1 from public.organization_members m
    join public.organizations o on o.id=m.organization_id
    join public.organization_module_permissions mp on mp.organization_id=o.id
    where m.organization_id=p_organization_id and m.user_id=(select auth.uid())
      and m.is_active=true and o.status <> 'suspended'
      and mp.module_key=p_module_key and mp.is_enabled=true
  );
$$;
revoke all on function public.has_org_module(uuid,text) from public,anon;
grant execute on function public.has_org_module(uuid,text) to authenticated;

alter table public.module_catalog enable row level security;
alter table public.organization_module_permissions enable row level security;
drop policy if exists module_catalog_select_authenticated on public.module_catalog;
create policy module_catalog_select_authenticated on public.module_catalog for select to authenticated
using ((select auth.uid()) is not null);
drop policy if exists module_permissions_select_member_or_platform_admin on public.organization_module_permissions;
create policy module_permissions_select_member_or_platform_admin on public.organization_module_permissions for select to authenticated
using ((select auth.uid()) is not null and (
  exists(select 1 from public.organization_members m where m.organization_id=organization_module_permissions.organization_id and m.user_id=(select auth.uid()) and m.is_active=true)
  or (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin'
));
drop policy if exists module_permissions_insert_platform_admin on public.organization_module_permissions;
create policy module_permissions_insert_platform_admin on public.organization_module_permissions for insert to authenticated
with check ((select auth.uid()) is not null and (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin');
drop policy if exists module_permissions_update_platform_admin on public.organization_module_permissions;
create policy module_permissions_update_platform_admin on public.organization_module_permissions for update to authenticated
using ((select auth.uid()) is not null and (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin')
with check ((select auth.uid()) is not null and (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin');
drop policy if exists module_permissions_delete_platform_admin on public.organization_module_permissions;
create policy module_permissions_delete_platform_admin on public.organization_module_permissions for delete to authenticated
using ((select auth.uid()) is not null and (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin');

-- Only the privileged Edge Function writes permissions; browser clients are read-only.
revoke insert, update, delete on public.organization_module_permissions from authenticated;
grant select on public.organization_module_permissions to authenticated;
grant select on public.module_catalog to authenticated;

-- Exclude anonymous Auth sessions even though Supabase assigns them the authenticated DB role.
create or replace function public.has_org_module(p_organization_id uuid,p_module_key text)
returns boolean language sql stable security invoker set search_path = public as $$
  select (select auth.uid()) is not null
    and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false
    and exists (
      select 1 from public.organization_members m
      join public.organizations o on o.id=m.organization_id
      join public.organization_module_permissions mp on mp.organization_id=o.id
      where m.organization_id=p_organization_id and m.user_id=(select auth.uid())
        and m.is_active=true and o.status <> 'suspended'
        and mp.module_key=p_module_key and mp.is_enabled=true
    );
$$;

-- Browser clients may read permissions but can only change them through the audited Edge Function.
revoke insert,update,delete on public.organization_module_permissions from authenticated;
grant select on public.organization_module_permissions to authenticated;

-- Harden the original tenant policies against anonymous Auth sessions.
drop policy if exists profile_select_own on public.profiles;
create policy profile_select_own on public.profiles for select to authenticated
using ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (select auth.uid())=id);
drop policy if exists profile_update_own on public.profiles;
create policy profile_update_own on public.profiles for update to authenticated
using ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (select auth.uid())=id)
with check ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (select auth.uid())=id);
drop policy if exists organization_select_member_or_platform_admin on public.organizations;
create policy organization_select_member_or_platform_admin on public.organizations for select to authenticated
using ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (
  exists(select 1 from public.organization_members m where m.organization_id=organizations.id and m.user_id=(select auth.uid()) and m.is_active=true)
  or (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin'
));
drop policy if exists organization_update_owner_or_platform_admin on public.organizations;
create policy organization_update_owner_or_platform_admin on public.organizations for update to authenticated
using ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (
  exists(select 1 from public.organization_members m where m.organization_id=organizations.id and m.user_id=(select auth.uid()) and m.is_active=true and m.role in ('owner','admin'))
  or (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin'
))
with check ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (
  exists(select 1 from public.organization_members m where m.organization_id=organizations.id and m.user_id=(select auth.uid()) and m.is_active=true and m.role in ('owner','admin'))
  or (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin'
));
drop policy if exists membership_select_self_or_platform_admin on public.organization_members;
create policy membership_select_self_or_platform_admin on public.organization_members for select to authenticated
using ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (
  user_id=(select auth.uid()) or (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin'
));
drop policy if exists audit_select_platform_admin on public.platform_audit_logs;
create policy audit_select_platform_admin on public.platform_audit_logs for select to authenticated
using ((select auth.uid()) is not null and coalesce((select auth.jwt() ->> 'is_anonymous')::boolean,false)=false and (select auth.jwt() -> 'app_metadata' ->> 'role')='super_admin');
