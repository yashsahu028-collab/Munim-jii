begin;
-- Read-only party ledger; source RLS and module permissions both apply.
create view public.party_ledger with (security_invoker=true) as
select organization_id,customer_id as party_id,'customer'::text as party_type,id as entry_id,created_at,'Invoice'::text as entry_type,invoice_number as reference,total as increase,0::numeric as decrease from public.sales_invoices where customer_id is not null and public.can_bill(organization_id) and public.can_manage_customers(organization_id)
union all
select p.organization_id,i.customer_id,'customer',p.id,p.created_at,'Payment',p.reference,0,p.amount from public.invoice_payments p join public.sales_invoices i on i.id=p.invoice_id and i.organization_id=p.organization_id where i.customer_id is not null and public.can_bill(p.organization_id) and public.can_manage_customers(p.organization_id)
union all
select organization_id,supplier_id,'supplier',id,created_at,'Purchase',supplier_reference,total,0 from public.purchase_invoices where public.can_purchase(organization_id)
union all
select p.organization_id,i.supplier_id,'supplier',p.id,p.created_at,'Payment',p.reference,0,p.amount from public.supplier_payments p join public.purchase_invoices i on i.id=p.purchase_id and i.organization_id=p.organization_id where public.can_purchase(p.organization_id);
revoke all on public.party_ledger from public,anon,authenticated;
grant select on public.party_ledger to authenticated;
commit;
