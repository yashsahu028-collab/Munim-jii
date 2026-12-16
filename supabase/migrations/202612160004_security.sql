begin;
-- Tenant consistency, finite numeric values, and query indexes.
alter table public.sales_invoices add constraint sales_invoices_org_id_unique unique(organization_id,id);
alter table public.invoice_payments add constraint payment_invoice_tenant_fk foreign key(organization_id,invoice_id) references public.sales_invoices(organization_id,id);
alter table public.inventory_products add constraint product_finite_numbers check (purchase_price::text not in ('NaN','Infinity','-Infinity') and selling_price::text not in ('NaN','Infinity','-Infinity') and low_stock::text not in ('NaN','Infinity','-Infinity'));
alter table public.inventory_movements add constraint movement_finite_quantity check(quantity::text not in ('NaN','Infinity','-Infinity'));
alter table public.customers add constraint customer_finite_credit check(credit_limit::text not in ('NaN','Infinity','-Infinity'));
create index if not exists invoices_org_created_idx on public.sales_invoices(organization_id,created_at desc,id);
create index if not exists payments_org_created_idx on public.invoice_payments(organization_id,created_at desc,id);
create index if not exists payments_org_invoice_idx on public.invoice_payments(organization_id,invoice_id);
create index if not exists movements_org_created_idx on public.inventory_movements(organization_id,created_at desc,id);
create index if not exists members_user_org_active_idx on public.organization_members(user_id,organization_id) where is_active;
revoke all on public.sales_invoices,public.invoice_payments,public.inventory_products,public.inventory_movements,public.customers,public.business_invoice_settings from public,anon;
revoke insert,update,delete,truncate,references,trigger on public.sales_invoices,public.invoice_payments from authenticated;
create or replace function public.create_sales_invoice(p_org uuid,p_request uuid,p_customer uuid,p_mode text,p_items jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare p record; c jsonb; b jsonb; s jsonb; x jsonb; lines jsonb:='[]'; qty numeric; rate numeric; disc numeric; gross numeric; base numeric; tax numeric; a numeric:=0; d numeric:=0; cg numeric:=0; sg numeric:=0; ig numeric:=0; n text; prefix text; existing uuid;
begin
 if p_request is null then raise exception 'Request ID required'; end if;
 if auth.uid() is null or not public.can_bill(p_org) then raise exception 'Billing or inventory access denied'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_org::text,0));
 select id into existing from public.sales_invoices where id=p_request and organization_id=p_org; if found then return existing; end if;
 if p_mode not in ('none','intra','inter') or p_mode is null or jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) not between 1 and 100 then raise exception 'Invalid invoice'; end if;
 select jsonb_build_object('name',name,'legal_name',legal_name,'gstin',gstin,'address',address,'phone',phone,'email',email,'logo_url',logo_url) into b from public.organizations where id=p_org;
 if p_mode<>'none' and coalesce(b->>'gstin','') !~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][A-Z0-9]Z[A-Z0-9]$' then raise exception 'Configure a valid business GSTIN first'; end if;
 select to_jsonb(t)-'organization_id' into s from public.business_invoice_settings t where organization_id=p_org; b:=b||coalesce(s,'{}');
 c:='{"name":"Walk-in customer"}';
 if p_customer is not null then
 if not public.can_manage_customers(p_org) then raise exception 'Customer access denied'; end if;
 select jsonb_build_object('name',name,'address',address,'gstin',gstin,'phone',phone) into c from public.customers where organization_id=p_org and id=p_customer and not archived;
 if not found then raise exception 'Customer unavailable'; end if; end if;
 for x in select value from jsonb_array_elements(p_items) order by value->>'product_id' loop
 qty:=(x->>'quantity')::numeric; disc:=coalesce((x->>'discount')::numeric,0);
 if qty is null or qty::text in ('NaN','Infinity','-Infinity') or disc::text in ('NaN','Infinity','-Infinity') or qty<=0 or qty>1000000 or qty<>round(qty,3) or disc<0 or disc<>round(disc,2) then raise exception 'Invalid quantity or discount'; end if;
 select * into p from public.inventory_products where organization_id=p_org and id=(x->>'product_id')::uuid and not archived for update;
 if not found then raise exception 'Product unavailable'; end if;
 rate:=case when p_mode='none' then 0 else p.gst_rate end; gross:=round(qty*p.selling_price,2); if disc>gross then raise exception 'Discount exceeds price'; end if; base:=gross-disc; tax:=round(base*rate/100,2);
 a:=a+gross; d:=d+disc;
 if p_mode='intra' then cg:=cg+round(tax/2,2); sg:=sg+tax-round(tax/2,2); elsif p_mode='inter' then ig:=ig+tax; end if;
 insert into public.inventory_movements(organization_id,product_id,quantity,note,created_by) values(p_org,p.id,-qty,'Invoice '||p_request::text,auth.uid());
 lines:=lines||jsonb_build_array(jsonb_build_object('product_id',p.id,'name',p.name,'sku',p.sku,'hsn',p.hsn,'unit',p.unit,'quantity',qty,'price',p.selling_price,'discount',disc,'gst_rate',rate,'tax',tax,'total',base+tax));
 end loop;
 prefix:=coalesce(s->>'invoice_prefix','INV'); select prefix||'-'||lpad((count(*)+1)::text,greatest(6,length((count(*)+1)::text)),'0') into n from public.sales_invoices where organization_id=p_org;
 insert into public.sales_invoices(id,organization_id,invoice_number,customer_id,customer_snapshot,business_snapshot,items,tax_mode,subtotal,discount,cgst,sgst,igst,total) values(p_request,p_org,n,p_customer,c,b,lines,p_mode,a,d,cg,sg,ig,a-d+cg+sg+ig);
 return p_request;
end; $$;

revoke all on function public.create_sales_invoice(uuid,uuid,uuid,text,jsonb) from public,anon;
grant execute on function public.create_sales_invoice(uuid,uuid,uuid,text,jsonb) to authenticated;
commit;
