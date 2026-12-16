begin;
create table public.invoice_payments(id uuid primary key, invoice_id uuid not null references public.sales_invoices(id), organization_id uuid not null references public.organizations(id), amount numeric(16,2) not null check(amount>0), method text not null check(method in ('cash','upi','card','bank')), reference text not null default '', created_by uuid not null, created_at timestamptz not null default now());
create index on public.invoice_payments(invoice_id);
alter table public.invoice_payments enable row level security;
revoke all on public.invoice_payments from public,anon,authenticated;
grant select on public.invoice_payments to authenticated;
create policy payment_read on public.invoice_payments for select to authenticated using(public.can_bill(organization_id));
create function public.record_invoice_payment(p_org uuid,p_invoice uuid,p_request uuid,p_amount numeric,p_method text,p_reference text) returns uuid language plpgsql security definer set search_path='' as $$
declare inv record; paid numeric; prior record;
begin
 if auth.uid() is null or not public.can_bill(p_org) then raise exception 'Payment access denied'; end if;
 select * into inv from public.sales_invoices where id=p_invoice and organization_id=p_org for update;
 if not found then raise exception 'Invoice unavailable'; end if;
 select * into prior from public.invoice_payments where id=p_request;
 if found then if prior.organization_id=p_org and prior.invoice_id=p_invoice and prior.amount=p_amount and prior.method=p_method and prior.reference=coalesce(p_reference,'') then return p_request; end if; raise exception 'Request conflict'; end if;
 if p_amount is null or p_amount::text in ('NaN','Infinity','-Infinity') or p_amount<=0 or p_amount<>round(p_amount,2) or p_method is null or p_method not in ('cash','upi','card','bank') or length(coalesce(p_reference,''))>200 then raise exception 'Invalid payment'; end if;
 select coalesce(sum(amount),0) into paid from public.invoice_payments where invoice_id=p_invoice;
 if p_amount>inv.total-paid then raise exception 'Payment exceeds outstanding amount'; end if;
 insert into public.invoice_payments(id,invoice_id,organization_id,amount,method,reference,created_by) values(p_request,p_invoice,p_org,p_amount,p_method,coalesce(p_reference,''),auth.uid()); return p_request;
end; $$;
revoke all on function public.record_invoice_payment(uuid,uuid,uuid,numeric,text,text) from public,anon;
grant execute on function public.record_invoice_payment(uuid,uuid,uuid,numeric,text,text) to authenticated;
create view public.invoice_balances with (security_invoker=true) as select i.*,coalesce(p.paid,0) as paid, i.total-coalesce(p.paid,0) as outstanding from public.sales_invoices i left join (select invoice_id,sum(amount) paid from public.invoice_payments group by invoice_id) p on p.invoice_id=i.id;
revoke all on public.invoice_balances from public,anon,authenticated;
grant select on public.invoice_balances to authenticated;
commit;
