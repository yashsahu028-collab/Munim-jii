begin;
create function public.can_manage_inventory(p_org uuid) returns boolean language sql stable security invoker set search_path='' as $$
 select public.has_org_module(p_org,'inventory_management') and exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=(select auth.uid()) and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial'));
$$;
revoke all on function public.can_manage_inventory(uuid) from public,anon;
grant execute on function public.can_manage_inventory(uuid) to authenticated;
create table public.inventory_products(id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id), name text not null check(length(trim(name))>0), sku text not null check(length(trim(sku))>0), category text not null default '', barcode text not null default '', hsn text not null default '', unit text not null default 'pcs', purchase_price numeric(14,2) not null check(purchase_price>=0), selling_price numeric(14,2) not null check(selling_price>=0), gst_rate numeric(5,2) not null check(gst_rate between 0 and 100), low_stock numeric(14,3) not null check(low_stock>=0), archived boolean not null default false, unique(organization_id,sku), unique(organization_id,id));
create table public.inventory_movements(id uuid primary key default gen_random_uuid(), organization_id uuid not null, product_id uuid not null, quantity numeric(14,3) not null check(quantity<>0), note text not null default '', created_at timestamptz not null default now(), created_by uuid not null default auth.uid(), foreign key(organization_id,product_id) references public.inventory_products(organization_id,id));
create index on public.inventory_movements(organization_id,product_id);
alter table public.inventory_products enable row level security;
alter table public.inventory_movements enable row level security;
revoke all on public.inventory_products,public.inventory_movements from anon,authenticated;
grant select,insert on public.inventory_products to authenticated;
grant select on public.inventory_movements to authenticated;
grant insert(organization_id,product_id,quantity,note) on public.inventory_movements to authenticated;
grant update(name,sku,category,barcode,hsn,unit,purchase_price,selling_price,gst_rate,low_stock,archived) on public.inventory_products to authenticated;
create policy inventory_products_read on public.inventory_products for select to authenticated using(public.can_manage_inventory(organization_id));
create policy inventory_products_insert on public.inventory_products for insert to authenticated with check(public.can_manage_inventory(organization_id));
create policy inventory_products_update on public.inventory_products for update to authenticated using(public.can_manage_inventory(organization_id)) with check(public.can_manage_inventory(organization_id));
create policy inventory_movements_read on public.inventory_movements for select to authenticated using(public.can_manage_inventory(organization_id));
create policy inventory_movements_insert on public.inventory_movements for insert to authenticated with check(public.can_manage_inventory(organization_id) and created_by=(select auth.uid()));
-- Serialize movements per product and reject negative stock, including concurrent requests.
create function public.validate_inventory_movement() returns trigger language plpgsql security invoker set search_path='' as $$
declare inactive boolean; balance numeric;
begin
 select archived into inactive from public.inventory_products where id=new.product_id and organization_id=new.organization_id for update;
 if not found or inactive then raise exception 'Product unavailable or archived'; end if;
 select coalesce(sum(quantity),0) into balance from public.inventory_movements where organization_id=new.organization_id and product_id=new.product_id;
 if balance+new.quantity<0 then raise exception 'Insufficient stock'; end if;
 new.created_at=now(); return new;
end; $$;
create trigger validate_inventory_movement before insert on public.inventory_movements for each row execute function public.validate_inventory_movement();
create view public.inventory_balances with (security_invoker=true) as select p.*,coalesce((select sum(m.quantity) from public.inventory_movements m where m.organization_id=p.organization_id and m.product_id=p.id),0) as stock from public.inventory_products p;
revoke all on public.inventory_balances from public,anon,authenticated;
grant select on public.inventory_balances to authenticated;
commit;
