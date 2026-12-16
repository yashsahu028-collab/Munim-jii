begin;
create function public.can_manage_customers(p_org uuid) returns boolean language sql stable security invoker set search_path='' as $$
 select public.has_org_module(p_org,'customer_management') and exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial'));
$$;
revoke all on function public.can_manage_customers(uuid) from public,anon;
grant execute on function public.can_manage_customers(uuid) to authenticated;
create table public.customers(id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id), name text not null check(length(trim(name)) between 1 and 200), phone text not null default '', email text not null default '', address text not null default '', gstin text not null default '' check(gstin='' or gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][A-Z0-9]Z[A-Z0-9]$'), customer_type text not null default 'retail' check(customer_type in ('retail','wholesale')), credit_limit numeric(14,2) not null default 0 check(credit_limit>=0), notes text not null default '', archived boolean not null default false, created_at timestamptz not null default now(), unique(organization_id,id));
create index on public.customers(organization_id,name);
alter table public.customers enable row level security;
revoke all on public.customers from public,anon,authenticated;
grant select on public.customers to authenticated;
grant insert(organization_id,name,phone,email,address,gstin,customer_type,credit_limit,notes) on public.customers to authenticated;
grant update(name,phone,email,address,gstin,customer_type,credit_limit,notes,archived) on public.customers to authenticated;
create policy customers_read on public.customers for select to authenticated using(public.can_manage_customers(organization_id));
create policy customers_insert on public.customers for insert to authenticated with check(public.can_manage_customers(organization_id));
create policy customers_update on public.customers for update to authenticated using(public.can_manage_customers(organization_id)) with check(public.can_manage_customers(organization_id));
commit;
