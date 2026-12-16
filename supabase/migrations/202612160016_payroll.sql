begin;
create table public.staff_monthly_payroll (
 organization_id uuid not null, employee_id uuid not null, month date not null check(extract(day from month)=1),
 monthly_salary numeric(12,2) not null check(monthly_salary between 0 and 999999999),
 working_days integer not null check(working_days between 1 and 31),
 primary key(organization_id,employee_id,month), foreign key(organization_id,employee_id) references public.employee_directory(organization_id,id)
);
create table public.staff_salary_payments (
 id uuid primary key default gen_random_uuid(), organization_id uuid not null, employee_id uuid not null, month date not null,
 kind text not null check(kind in ('advance','salary')), amount numeric(12,2) not null check(amount between 0.01 and 999999999),
 created_at timestamptz not null default now(), foreign key(organization_id,employee_id,month) references public.staff_monthly_payroll(organization_id,employee_id,month)
);
alter table public.staff_monthly_payroll enable row level security;
alter table public.staff_salary_payments enable row level security;
revoke all on public.staff_monthly_payroll,public.staff_salary_payments from public,anon,authenticated;
grant select on public.staff_monthly_payroll,public.staff_salary_payments to authenticated;
grant insert(organization_id,employee_id,month,monthly_salary,working_days),update(monthly_salary,working_days) on public.staff_monthly_payroll to authenticated;
grant insert(id,organization_id,employee_id,month,kind,amount) on public.staff_salary_payments to authenticated;
create policy payroll_read on public.staff_monthly_payroll for select to authenticated using(public.can_business_tool(organization_id,'employee_management'));
create policy payroll_insert on public.staff_monthly_payroll for insert to authenticated with check(public.can_business_tool(organization_id,'employee_management'));
create policy payroll_update on public.staff_monthly_payroll for update to authenticated using(public.can_business_tool(organization_id,'employee_management')) with check(public.can_business_tool(organization_id,'employee_management'));
create policy salary_read on public.staff_salary_payments for select to authenticated using(public.can_business_tool(organization_id,'employee_management'));
create policy salary_insert on public.staff_salary_payments for insert to authenticated with check(public.can_business_tool(organization_id,'employee_management'));
commit;
