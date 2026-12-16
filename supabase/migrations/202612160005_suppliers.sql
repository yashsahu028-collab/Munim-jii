begin;
create function public.can_manage_suppliers(p_org uuid) returns boolean language sql stable security invoker set search_path='' as $$
 select auth.uid() is not null and coalesce(auth.jwt()->>'is_anonymous','false')='false' and public.has_org_module(p_org,'supplier_management') and exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial'));
$$;
revoke all on function public.can_manage_suppliers(uuid) from public,anon;
grant execute on function public.can_manage_suppliers(uuid) to authenticated;
create table public.suppliers(id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id), name text not null check(length(trim(name)) between 1 and 200), phone text not null default '', email text not null default '', address text not null default '', gstin text not null default '' check(gstin='' or gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][A-Z0-9]Z[A-Z0-9]$'), supplier_type text not null default 'distributor' check(supplier_type in ('distributor','manufacturer','wholesaler','other')), credit_limit numeric(14,2) not null default 0 check(credit_limit>=0 and credit_limit::text not in ('NaN','Infinity','-Infinity')), notes text not null default '', archived boolean not null default false, created_at timestamptz not null default now(), unique(organization_id,id));
create index on public.suppliers(organization_id,name);
alter table public.suppliers enable row level security;
revoke all on public.suppliers from public,anon,authenticated;
grant select on public.suppliers to authenticated;
grant insert(organization_id,name,phone,email,address,gstin,supplier_type,credit_limit,notes) on public.suppliers to authenticated;
grant update(name,phone,email,address,gstin,supplier_type,credit_limit,notes,archived) on public.suppliers to authenticated;
create policy suppliers_read on public.suppliers for select to authenticated using(public.can_manage_suppliers(organization_id));
create policy suppliers_insert on public.suppliers for insert to authenticated with check(public.can_manage_suppliers(organization_id));
create policy suppliers_update on public.suppliers for update to authenticated using(public.can_manage_suppliers(organization_id)) with check(public.can_manage_suppliers(organization_id));
commit;
