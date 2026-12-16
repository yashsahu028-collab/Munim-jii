begin;
create function public.can_account(p_org uuid) returns boolean language sql stable security invoker set search_path='' as $$ select auth.uid() is not null and coalesce(auth.jwt()->>'is_anonymous','false')='false' and public.has_org_module(p_org,'accounting') and exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=auth.uid() and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial')) $$;
revoke all on function public.can_account(uuid) from public,anon;
grant execute on function public.can_account(uuid) to authenticated;
-- Each manual voucher is a balanced two-account entry by construction.
create table public.accounting_vouchers(id uuid primary key, organization_id uuid not null references public.organizations(id), entry_date date not null, narration text not null check(length(trim(narration)) between 1 and 300), debit_account text not null, credit_account text not null, amount numeric(16,2) not null check(amount>0 and amount::text not in ('NaN','Infinity','-Infinity')), created_by uuid not null default auth.uid(), created_at timestamptz not null default now(), check(debit_account<>credit_account), check(debit_account in ('Cash','Bank','Capital','Operating expenses','Other income','Fixed assets','Loans payable')), check(credit_account in ('Cash','Bank','Capital','Operating expenses','Other income','Fixed assets','Loans payable')));
alter table public.accounting_vouchers enable row level security;
revoke all on public.accounting_vouchers from public,anon,authenticated;
grant select on public.accounting_vouchers to authenticated;
grant insert(id,organization_id,entry_date,narration,debit_account,credit_account,amount) on public.accounting_vouchers to authenticated;
create policy voucher_read on public.accounting_vouchers for select to authenticated using(public.can_account(organization_id));
create policy voucher_insert on public.accounting_vouchers for insert to authenticated with check(public.can_account(organization_id) and created_by=auth.uid() and entry_date<=(now() at time zone 'Asia/Kolkata')::date);
create index on public.accounting_vouchers(organization_id,entry_date,id);
-- Derived journals avoid double-posting historical or new source transactions.
create view public.accounting_journal with (security_invoker=true) as
select organization_id,id as source_id,'manual'::text as source,entry_date,narration,debit_account as account,amount as debit,0::numeric as credit from public.accounting_vouchers
union all select organization_id,id,'manual',entry_date,narration,credit_account,0,amount from public.accounting_vouchers
union all select i.organization_id,i.id,'sale',(i.created_at at time zone 'Asia/Kolkata')::date,i.invoice_number,l.account,l.debit,l.credit from public.sales_invoices i cross join lateral (values ('Accounts receivable',i.total,0::numeric),('Sales revenue',0,i.total-i.cgst-i.sgst-i.igst),('Output GST',0,i.cgst+i.sgst+i.igst)) l(account,debit,credit) where public.can_account(i.organization_id)
union all select i.organization_id,i.id,'purchase',i.invoice_date,i.supplier_reference,l.account,l.debit,l.credit from public.purchase_invoices i cross join lateral (values ('Purchases',i.total-i.cgst-i.sgst-i.igst,0::numeric),('Input GST',i.cgst+i.sgst+i.igst,0),('Accounts payable',0,i.total)) l(account,debit,credit) where public.can_account(i.organization_id)
union all select p.organization_id,p.id,'receipt',(p.created_at at time zone 'Asia/Kolkata')::date,p.reference,l.account,l.debit,l.credit from public.invoice_payments p cross join lateral (values (case when p.method='cash' then 'Cash' else 'Bank' end,p.amount,0::numeric),('Accounts receivable',0,p.amount)) l(account,debit,credit) where public.can_account(p.organization_id)
union all select p.organization_id,p.id,'supplier payment',(p.created_at at time zone 'Asia/Kolkata')::date,p.reference,l.account,l.debit,l.credit from public.supplier_payments p cross join lateral (values ('Accounts payable',p.amount,0::numeric),(case when p.method='cash' then 'Cash' else 'Bank' end,0,p.amount)) l(account,debit,credit) where public.can_account(p.organization_id);
revoke all on public.accounting_journal from public,anon,authenticated;
grant select on public.accounting_journal to authenticated;
commit;
