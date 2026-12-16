-- Run in SQL editor. Read-only structural assertions; no customer data changed.
begin;
do $$
declare t text;
begin
 foreach t in array array['sales_invoices','invoice_payments','inventory_products','inventory_movements','customers','business_invoice_settings'] loop
 if not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname=t and c.relrowsecurity) then raise exception 'RLS missing: %',t; end if;
 if has_table_privilege('anon','public.'||t,'SELECT,INSERT,UPDATE,DELETE') then raise exception 'Anonymous privilege: %',t; end if;
 end loop;
 foreach t in array array['sales_invoices','invoice_payments'] loop
 if has_table_privilege('authenticated','public.'||t,'INSERT,UPDATE,DELETE,TRUNCATE') then raise exception 'Direct write privilege: %',t; end if;
 end loop;
 if has_function_privilege('anon','public.create_sales_invoice(uuid,uuid,uuid,text,jsonb)','EXECUTE') or has_function_privilege('anon','public.record_invoice_payment(uuid,uuid,uuid,numeric,text,text)','EXECUTE') then raise exception 'Anonymous RPC access'; end if;
 if not exists(select 1 from pg_constraint where conrelid='public.invoice_payments'::regclass and conname='payment_invoice_tenant_fk' and convalidated) then raise exception 'Payment tenant constraint missing'; end if;
end $$;
select 'Structural checks passed' as result;
rollback;
