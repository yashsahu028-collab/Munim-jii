begin;
create table public.accounting_openings (
 organization_id uuid primary key references public.organizations(id),
 entry_date date not null,
 cash numeric(16,2) not null check(cash between 0 and 99999999999999.99),
 bank numeric(16,2) not null check(bank between 0 and 99999999999999.99),
 fixed_assets numeric(16,2) not null check(fixed_assets between 0 and 99999999999999.99),
 loans numeric(16,2) not null check(loans between 0 and 99999999999999.99),
 equity numeric(18,2) generated always as (cash+bank+fixed_assets-loans) stored,
 created_by uuid not null default auth.uid(), created_at timestamptz not null default now()
);
alter table public.accounting_openings enable row level security;
revoke all on public.accounting_openings from public,anon,authenticated;
grant select on public.accounting_openings to authenticated;
grant insert(organization_id,entry_date,cash,bank,fixed_assets,loans) on public.accounting_openings to authenticated;
create policy opening_read on public.accounting_openings for select to authenticated using(public.can_account(organization_id));
create policy opening_insert on public.accounting_openings for insert to authenticated with check(public.can_account(organization_id) and created_by=auth.uid() and entry_date <= (now() at time zone 'Asia/Kolkata')::date);
create view public.accounting_opening_journal with (security_invoker=true) as
select o.organization_id,o.organization_id as source_id,'opening'::text as source,o.entry_date,'Opening balances'::text as narration,l.account,l.debit,l.credit from public.accounting_openings o cross join lateral (values ('Cash',o.cash,0::numeric),('Bank',o.bank,0::numeric),('Fixed assets',o.fixed_assets,0::numeric),('Loans payable',0::numeric,o.loans),('Capital',greatest(-o.equity,0),greatest(o.equity,0))) l(account,debit,credit) where l.debit<>0 or l.credit<>0;
revoke all on public.accounting_opening_journal from public,anon,authenticated;
grant select on public.accounting_opening_journal to authenticated;
commit;
