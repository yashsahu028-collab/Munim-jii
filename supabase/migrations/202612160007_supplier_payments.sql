begin;
create table public.supplier_payments(id uuid primary key, organization_id uuid not null, purchase_id uuid not null, amount numeric(16,2) not null check(amount>0 and amount::text not in ('NaN','Infinity','-Infinity')), method text not null check(method in ('cash','upi','card','bank','cheque')), reference text not null default '' check(length(reference)<=200), created_by uuid not null, created_at timestamptz not null default now(), foreign key(organization_id,purchase_id) references public.purchase_invoices(organization_id,id));
create index on public.supplier_payments(organization_id,purchase_id,created_at);
alter table public.supplier_payments enable row level security;
revoke all on public.supplier_payments from public,anon,authenticated;
grant select on public.supplier_payments to authenticated;
create policy supplier_payment_read on public.supplier_payments for select to authenticated using(public.can_purchase(organization_id));
create function purchase_private.record_supplier_payment(p_org uuid,p_purchase uuid,p_request uuid,p_amount numeric,p_method text,p_reference text) returns uuid language plpgsql security definer set search_path='' as $$
declare inv public.purchase_invoices%rowtype; prior public.supplier_payments%rowtype; paid numeric;
begin
 if auth.uid() is null or public.can_purchase(p_org) is not true then raise exception 'Payment access denied'; end if;
 if p_request is null or p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<=0 or p_amount<>round(p_amount,2) or p_method is null or p_method not in ('cash','upi','card','bank','cheque') or length(coalesce(p_reference,''))>200 then raise exception 'Invalid payment'; end if;
 select * into inv from public.purchase_invoices where organization_id=p_org and id=p_purchase for update;
 if not found then raise exception 'Purchase unavailable'; end if;
 select * into prior from public.supplier_payments where id=p_request;
 if found then if prior.organization_id=p_org and prior.purchase_id=p_purchase and prior.amount=p_amount and prior.method=p_method and prior.reference=coalesce(p_reference,'') then return prior.id; end if; raise exception 'Request conflict'; end if;
 select coalesce(sum(amount),0) into paid from public.supplier_payments where organization_id=p_org and purchase_id=p_purchase;
 if p_amount>inv.total-paid then raise exception 'Payment exceeds outstanding amount'; end if;
 insert into public.supplier_payments(id,organization_id,purchase_id,amount,method,reference,created_by) values(p_request,p_org,p_purchase,p_amount,p_method,coalesce(p_reference,''),auth.uid()); return p_request;
end; $$;
revoke all on function purchase_private.record_supplier_payment(uuid,uuid,uuid,numeric,text,text) from public,anon;
grant execute on function purchase_private.record_supplier_payment(uuid,uuid,uuid,numeric,text,text) to authenticated;
create function public.record_supplier_payment(p_org uuid,p_purchase uuid,p_request uuid,p_amount numeric,p_method text,p_reference text) returns uuid language sql security invoker set search_path='' as $$ select purchase_private.record_supplier_payment(p_org,p_purchase,p_request,p_amount,p_method,p_reference) $$;
revoke all on function public.record_supplier_payment(uuid,uuid,uuid,numeric,text,text) from public,anon;
grant execute on function public.record_supplier_payment(uuid,uuid,uuid,numeric,text,text) to authenticated;
create view public.purchase_balances with (security_invoker=true) as select i.*,coalesce(p.paid,0) paid,i.total-coalesce(p.paid,0) outstanding from public.purchase_invoices i left join (select organization_id,purchase_id,sum(amount) paid from public.supplier_payments group by organization_id,purchase_id) p on p.organization_id=i.organization_id and p.purchase_id=i.id;
revoke all on public.purchase_balances from public,anon,authenticated;
grant select on public.purchase_balances to authenticated;
commit;
