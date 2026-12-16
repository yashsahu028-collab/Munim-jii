begin;
create function public.can_report_gst(p_org uuid) returns boolean language sql stable security invoker set search_path='' as $$
 select auth.uid() is not null and coalesce(auth.jwt()->>'is_anonymous','false')='false' and public.has_org_module(p_org,'gst_reports') and public.can_bill(p_org) and public.can_purchase(p_org) and exists(select 1 from public.organization_members m join public.organizations o on o.id=m.organization_id where m.organization_id=p_org and m.user_id=auth.uid() and m.is_active and m.role in ('owner','admin') and o.status in ('active','trial'));
$$;
revoke all on function public.can_report_gst(uuid) from public,anon;
grant execute on function public.can_report_gst(uuid) to authenticated;
-- Existing source RLS remains unchanged. Require both source permissions to prevent incomplete reports.
create view public.gst_register with (security_invoker=true) as
select organization_id,id, 'sale'::text as direction,(created_at at time zone 'Asia/Kolkata')::date as document_date,invoice_number as reference,customer_snapshot as party,business_snapshot->>'gstin' as business_gstin,tax_mode,subtotal-discount as taxable_base,cgst,sgst,igst,total,items from public.sales_invoices where public.can_report_gst(organization_id)
union all
select organization_id,id,'purchase',invoice_date,supplier_reference,supplier_snapshot,null::text,tax_mode,subtotal,cgst,sgst,igst,total,items from public.purchase_invoices where public.can_report_gst(organization_id);
revoke all on public.gst_register from public,anon,authenticated;
grant select on public.gst_register to authenticated;
create index if not exists gst_purchase_date_idx on public.purchase_invoices(organization_id,invoice_date,id);
commit;
