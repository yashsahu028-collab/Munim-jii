begin;
create function public.can_business_tool(p_org uuid,p_module text) returns boolean language sql stable security invoker set search_path='' as $$ select auth.uid() is not null and coalesce(auth.jwt()->>'is_anonymous','false')='false' and public.has_org_module(p_org,p_module) and exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=auth.uid() and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial')); $$;
revoke all on function public.can_business_tool(uuid,text) from public,anon;
grant execute on function public.can_business_tool(uuid,text) to authenticated;
create table public.employee_directory(id uuid primary key default gen_random_uuid(),organization_id uuid not null references public.organizations(id),name text not null check(length(trim(name)) between 1 and 150),job_title text not null default '',active boolean not null default true,unique(organization_id,id));
create table public.employee_attendance(organization_id uuid not null,employee_id uuid not null,day date not null,status text not null check(status in ('present','absent','leave')),primary key(organization_id,employee_id,day),foreign key(organization_id,employee_id) references public.employee_directory(organization_id,id));
create table public.warehouse_locations(id uuid primary key default gen_random_uuid(),organization_id uuid not null references public.organizations(id),name text not null check(length(trim(name)) between 1 and 150),unique(organization_id,name),unique(organization_id,id));
create table public.warehouse_allocations(organization_id uuid not null,warehouse_id uuid not null,product_id uuid not null,quantity numeric(14,3) not null check(quantity>=0 and quantity::text not in ('NaN','Infinity','-Infinity')),primary key(organization_id,warehouse_id,product_id),foreign key(organization_id,warehouse_id) references public.warehouse_locations(organization_id,id),foreign key(organization_id,product_id) references public.inventory_products(organization_id,id));
alter table public.employee_directory enable row level security;
revoke all on public.employee_directory from public,anon,authenticated;
grant select on public.employee_directory to authenticated;
create policy tool_read on public.employee_directory for select to authenticated using(public.can_business_tool(organization_id,'employee_management'));
grant insert(organization_id,name,job_title) on public.employee_directory to authenticated;
create policy tool_insert on public.employee_directory for insert to authenticated with check(public.can_business_tool(organization_id,'employee_management'));

alter table public.employee_attendance enable row level security;
revoke all on public.employee_attendance from public,anon,authenticated;
grant select on public.employee_attendance to authenticated;
create policy tool_read on public.employee_attendance for select to authenticated using(public.can_business_tool(organization_id,'employee_management'));
grant insert(organization_id,employee_id,day,status) on public.employee_attendance to authenticated;
create policy tool_insert on public.employee_attendance for insert to authenticated with check(public.can_business_tool(organization_id,'employee_management'));

alter table public.warehouse_locations enable row level security;
revoke all on public.warehouse_locations from public,anon,authenticated;
grant select on public.warehouse_locations to authenticated;
create policy tool_read on public.warehouse_locations for select to authenticated using(public.can_business_tool(organization_id,'multi_warehouse'));
grant insert(organization_id,name) on public.warehouse_locations to authenticated;
create policy tool_insert on public.warehouse_locations for insert to authenticated with check(public.can_business_tool(organization_id,'multi_warehouse'));

alter table public.warehouse_allocations enable row level security;
revoke all on public.warehouse_allocations from public,anon,authenticated;
grant select on public.warehouse_allocations to authenticated;
create policy tool_read on public.warehouse_allocations for select to authenticated using(public.can_business_tool(organization_id,'multi_warehouse'));

grant update(active) on public.employee_directory to authenticated;
create policy employee_update on public.employee_directory for update to authenticated using(public.can_business_tool(organization_id,'employee_management')) with check(public.can_business_tool(organization_id,'employee_management'));
grant update(status) on public.employee_attendance to authenticated;
create policy attendance_update on public.employee_attendance for update to authenticated using(public.can_business_tool(organization_id,'employee_management')) with check(public.can_business_tool(organization_id,'employee_management'));
create schema if not exists tools_private;
revoke all on schema tools_private from public,anon;
grant usage on schema tools_private to authenticated;
create function tools_private.allocate(p_org uuid,p_product uuid,p_warehouse uuid,p_quantity numeric) returns void language plpgsql security definer set search_path='' as $$ declare available numeric; allocated numeric; begin
if auth.uid() is null or public.can_business_tool(p_org,'multi_warehouse') is not true or public.can_manage_inventory(p_org) is not true then raise exception 'Access denied'; end if;
if p_quantity is null or p_quantity::text in ('NaN','Infinity','-Infinity') or p_quantity<0 or p_quantity<>round(p_quantity,3) then raise exception 'Invalid quantity'; end if;
perform 1 from public.inventory_products where organization_id=p_org and id=p_product and not archived for update; if not found then raise exception 'Invalid product'; end if;
select coalesce(sum(quantity),0) into available from public.inventory_movements where organization_id=p_org and product_id=p_product;
select coalesce(sum(quantity),0) into allocated from public.warehouse_allocations where organization_id=p_org and product_id=p_product and warehouse_id<>p_warehouse;
if allocated+p_quantity>available then raise exception 'Allocation exceeds available stock'; end if;
insert into public.warehouse_allocations values(p_org,p_warehouse,p_product,p_quantity) on conflict(organization_id,warehouse_id,product_id) do update set quantity=excluded.quantity;
end; $$;
revoke all on function tools_private.allocate(uuid,uuid,uuid,numeric) from public,anon;
grant execute on function tools_private.allocate(uuid,uuid,uuid,numeric) to authenticated;
create function public.set_warehouse_allocation(p_org uuid,p_product uuid,p_warehouse uuid,p_quantity numeric) returns void language sql security invoker set search_path='' as $$ select tools_private.allocate(p_org,p_product,p_warehouse,p_quantity); $$;
revoke all on function public.set_warehouse_allocation(uuid,uuid,uuid,numeric) from public,anon;
grant execute on function public.set_warehouse_allocation(uuid,uuid,uuid,numeric) to authenticated;
-- Existing sales consume unallocated stock only. Release allocation before sale.
create function tools_private.guard_allocations() returns trigger language plpgsql security definer set search_path='' as $$ declare stock numeric; allocated numeric; begin
perform 1 from public.inventory_products where organization_id=new.organization_id and id=new.product_id for update;
select coalesce(sum(quantity),0) into stock from public.inventory_movements where organization_id=new.organization_id and product_id=new.product_id;
select coalesce(sum(quantity),0) into allocated from public.warehouse_allocations where organization_id=new.organization_id and product_id=new.product_id;
if new.quantity<0 and stock+new.quantity<allocated then raise exception 'Release warehouse allocation before stock out'; end if; return new; end; $$;
revoke all on function tools_private.guard_allocations() from public,anon,authenticated;
create trigger warehouse_allocation_guard before insert on public.inventory_movements for each row execute function tools_private.guard_allocations();
create unique index inventory_unique_barcode on public.inventory_products(organization_id,barcode) where barcode<>'';
commit;
