-- Restrict tenant updates to business profile columns; platform fields remain admin-only via RLS and trigger.
create or replace function public.guard_tenant_profile_update() returns trigger language plpgsql set search_path='' as $$
begin
 if current_user = 'authenticated' and coalesce(auth.jwt()->'app_metadata'->>'role','') <> 'super_admin' then
 if (to_jsonb(new) - array['name','legal_name','logo_url','gstin','email','phone','address','updated_at']) is distinct from (to_jsonb(old) - array['name','legal_name','logo_url','gstin','email','phone','address','updated_at']) then raise exception 'Platform fields are restricted'; end if;
 end if;
 return new;
end; $$;
drop trigger if exists guard_tenant_profile_update on public.organizations;
create trigger guard_tenant_profile_update before update on public.organizations for each row execute function public.guard_tenant_profile_update();
drop policy if exists tenant_profile_update on public.organizations;
create policy tenant_profile_update on public.organizations for update to authenticated using (status in ('active','trial') and exists(select 1 from public.organization_members m where m.organization_id=organizations.id and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin'))) with check (status in ('active','trial') and exists(select 1 from public.organization_members m where m.organization_id=organizations.id and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin')));
create table if not exists public.business_invoice_settings (
 organization_id uuid primary key references public.organizations(id) on delete cascade,
 bank_name text not null default '', account_number text not null default '', ifsc text not null default '', upi_id text not null default '', invoice_prefix text not null default 'INV', invoice_notes text not null default '', paper_size text not null default 'A4' check(paper_size in ('A4','80mm')),
 check(invoice_prefix ~ '^[A-Z0-9-]{1,12}$')
);
alter table public.business_invoice_settings enable row level security;
revoke all on public.business_invoice_settings from anon,authenticated;
grant select,insert,update on public.business_invoice_settings to authenticated;
create policy invoice_settings_owner on public.business_invoice_settings for all to authenticated using (exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=business_invoice_settings.organization_id and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial'))) with check (exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=business_invoice_settings.organization_id and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial')));
-- Synchronize previous backend grants.
grant select,insert,update,delete on public.organizations to service_role;
grant select,insert,update on public.organization_members to service_role;
grant insert on public.platform_audit_logs to service_role;
grant select on public.module_catalog to service_role;
grant select,insert,update on public.organization_module_permissions to service_role;
