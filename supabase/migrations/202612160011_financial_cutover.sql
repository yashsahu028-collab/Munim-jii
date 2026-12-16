begin;
create schema if not exists finance_private;
revoke all on schema finance_private from public,anon,authenticated;
grant usage on schema finance_private to authenticated;
create table finance_private.cutovers(org uuid primary key references public.organizations(id), day date not null, activated_at timestamptz not null default clock_timestamp());
create table finance_private.stock(org uuid not null, product uuid not null, qty numeric not null check(qty>=0), value numeric not null check(value>=0), primary key(org,product), foreign key(org,product) references public.inventory_products(organization_id,id));
create table finance_private.costs(movement uuid primary key references public.inventory_movements(id), org uuid not null, amount numeric not null, kind text not null);
create table finance_private.journal(org uuid not null, source text not null, ref uuid not null, day date not null, account text not null, amount numeric not null, flow text not null default '', primary key(org,source,ref,account));
revoke all on all tables in schema finance_private from public,anon,authenticated;
alter table finance_private.cutovers enable row level security;
alter table finance_private.stock enable row level security;
alter table finance_private.costs enable row level security;
alter table finance_private.journal enable row level security;
alter table public.inventory_movements add column finance_kind text, add column finance_cost numeric;
-- No client grants on the new columns. Only trusted invoice RPCs populate them.
create function finance_private.post(o uuid,s text,r uuid,d date,a text,v numeric,f text default '') returns void language sql set search_path='' as $$ insert into finance_private.journal values(o,s,r,d,a,v,f) $$;
create function finance_private.activate(o uuid, balances jsonb, costs jsonb) returns void language plpgsql security definer set search_path='' as $$
declare d date; p record; q numeric; c numeric; a text; v numeric; total numeric:=0; ar numeric; ap numeric;
begin
 if auth.uid() is null or public.can_account(o) is not true then raise exception 'Accounting access denied'; end if;
 lock table public.inventory_products,public.inventory_movements,public.sales_invoices,public.purchase_invoices,public.invoice_payments,public.supplier_payments,public.accounting_vouchers,public.accounting_openings in share row exclusive mode;
 if exists(select 1 from finance_private.cutovers where org=o) then raise exception 'Already activated'; end if;
 d:=(clock_timestamp() at time zone 'Asia/Kolkata')::date;
 insert into finance_private.cutovers(org,day) values(o,d);
 foreach a in array array['Cash','Bank','Fixed assets','Loans payable','Input GST','Output GST'] loop
 v:=(balances->>a)::numeric;
 if v is null or v::text in ('NaN','Infinity','-Infinity') or v<0 or v<>round(v,2) then raise exception 'Invalid opening balance %',a; end if;
 if a in ('Loans payable','Output GST') then v:=-v; end if;
 perform finance_private.post(o,'opening',o,d,a,v); total:=total+v;
 end loop;
 select coalesce((select sum(total) from public.sales_invoices where organization_id=o),0)-coalesce((select sum(amount) from public.invoice_payments where organization_id=o),0) into ar;
 select coalesce((select sum(total) from public.purchase_invoices where organization_id=o),0)-coalesce((select sum(amount) from public.supplier_payments where organization_id=o),0) into ap;
 if ar<0 or ap<0 then raise exception 'Invalid party balances'; end if;
 perform finance_private.post(o,'opening',o,d,'Accounts receivable',ar); perform finance_private.post(o,'opening',o,d,'Accounts payable',-ap); total:=total+ar-ap;
 for p in select id from public.inventory_products where organization_id=o loop
 select coalesce(sum(quantity),0) into q from public.inventory_movements where organization_id=o and product_id=p.id;
 c:=case when q=0 then 0 else (costs->>p.id::text)::numeric end;
 if c is null or c::text in ('NaN','Infinity','-Infinity') or c<0 or c<>round(c,2) then raise exception 'Verified unit cost required for %',p.id; end if;
 v:=round(q*c,2); insert into finance_private.stock values(o,p.id,q,v); total:=total+v;
 end loop;
 perform finance_private.post(o,'opening',o,d,'Inventory',coalesce((select sum(value) from finance_private.stock where org=o),0));
 perform finance_private.post(o,'opening',o,d,'Capital',-total);
end $$;
create function finance_private.movement() returns trigger language plpgsql security definer set search_path='' as $$
declare b finance_private.stock%rowtype; c numeric; k text; d date;
begin
 select day into d from finance_private.cutovers where org=new.organization_id; if not found then return new; end if;
 d:=(clock_timestamp() at time zone 'Asia/Kolkata')::date;
 insert into finance_private.stock values(new.organization_id,new.product_id,0,0) on conflict do nothing;
 select * into b from finance_private.stock where org=new.organization_id and product=new.product_id for update;
 k:=coalesce(new.finance_kind,'adjustment');
 if new.quantity>0 then
 if k='purchase' then c:=new.finance_cost; else raise exception 'After financial activation, stock additions must use purchase invoices'; end if;
 if c is null or c<0 or c::text in ('NaN','Infinity','-Infinity') then raise exception 'Invalid acquisition cost'; end if;
 update finance_private.stock set qty=qty+new.quantity,value=value+c where org=b.org and product=b.product;
 else
 if b.qty < -new.quantity or b.qty<=0 then raise exception 'Costed stock insufficient'; end if;
 c:=round(b.value*(-new.quantity)/b.qty,2);
 update finance_private.stock set qty=qty+new.quantity,value=value-c where org=b.org and product=b.product;
 perform finance_private.post(b.org,'stock',new.id,d,case when k='sale' then 'COGS' else 'Stock loss' end,c);
 perform finance_private.post(b.org,'stock',new.id,d,'Inventory',-c);
 end if;
 insert into finance_private.costs values(new.id,b.org,c,k); return new;
end $$;
create trigger finance_cost_movement after insert on public.inventory_movements for each row execute function finance_private.movement();
create function finance_private.transaction_post() returns trigger language plpgsql security definer set search_path='' as $$
declare o uuid:=new.organization_id; r uuid:=new.id; d date; cutoff date; t numeric; a text; f text; s text:=tg_table_name;
begin
 select day into cutoff from finance_private.cutovers where org=o; if not found then return new; end if;
 d:=(clock_timestamp() at time zone 'Asia/Kolkata')::date;
 if s='sales_invoices' then
 t:=new.cgst+new.sgst+new.igst;
 perform finance_private.post(o,s,r,d,'Accounts receivable',new.total); perform finance_private.post(o,s,r,d,'Sales revenue',t-new.total); perform finance_private.post(o,s,r,d,'Output GST',-t);
 elsif s='purchase_invoices' then
 if new.invoice_date<cutoff then raise exception 'Purchase before financial cutoff'; end if;
 t:=new.cgst+new.sgst+new.igst;
 perform finance_private.post(o,s,r,d,'Inventory',new.total-t); perform finance_private.post(o,s,r,d,'Input GST',t); perform finance_private.post(o,s,r,d,'Accounts payable',-new.total);
 elsif s='invoice_payments' then
 a:=case when new.method='cash' then 'Cash' else 'Bank' end;
 perform finance_private.post(o,s,r,d,a,new.amount,'Operating'); perform finance_private.post(o,s,r,d,'Accounts receivable',-new.amount);
 elsif s='supplier_payments' then
 a:=case when new.method='cash' then 'Cash' else 'Bank' end;
 perform finance_private.post(o,s,r,d,a,-new.amount,'Operating'); perform finance_private.post(o,s,r,d,'Accounts payable',new.amount);
 elsif s='accounting_vouchers' then
 if new.entry_date<cutoff then raise exception 'Voucher before financial cutoff'; end if;
 d:=new.entry_date;
 f:=case when new.debit_account in ('Cash','Bank') and new.credit_account in ('Cash','Bank') then 'Transfer' when 'Fixed assets' in (new.debit_account,new.credit_account) then 'Investing' when new.debit_account in ('Capital','Loans payable') or new.credit_account in ('Capital','Loans payable') then 'Financing' else 'Operating' end;
 perform finance_private.post(o,s,r,d,new.debit_account,new.amount,f); perform finance_private.post(o,s,r,d,new.credit_account,-new.amount,f);
 end if; return new;
end $$;
create trigger finance_post after insert on public.sales_invoices for each row execute function finance_private.transaction_post();
create trigger finance_post after insert on public.purchase_invoices for each row execute function finance_private.transaction_post();
create trigger finance_post after insert on public.invoice_payments for each row execute function finance_private.transaction_post();
create trigger finance_post after insert on public.supplier_payments for each row execute function finance_private.transaction_post();
create trigger finance_post after insert on public.accounting_vouchers for each row execute function finance_private.transaction_post();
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
 insert into public.inventory_movements(organization_id,product_id,quantity,note,created_by,finance_kind) values(p_org,p.id,-qty,'Invoice '||p_request::text,auth.uid(),'sale');
 lines:=lines||jsonb_build_array(jsonb_build_object('product_id',p.id,'name',p.name,'sku',p.sku,'hsn',p.hsn,'unit',p.unit,'quantity',qty,'price',p.selling_price,'discount',disc,'gst_rate',rate,'tax',tax,'total',base+tax));
 end loop;
 prefix:=coalesce(s->>'invoice_prefix','INV'); select prefix||'-'||lpad((count(*)+1)::text,greatest(6,length((count(*)+1)::text)),'0') into n from public.sales_invoices where organization_id=p_org;
 insert into public.sales_invoices(id,organization_id,invoice_number,customer_id,customer_snapshot,business_snapshot,items,tax_mode,subtotal,discount,cgst,sgst,igst,total) values(p_request,p_org,n,p_customer,c,b,lines,p_mode,a,d,cg,sg,ig,a-d+cg+sg+ig);
 return p_request;
end; $$;


create or replace function purchase_private.create_purchase(p_org uuid,p_request uuid,p_supplier uuid,p_reference text,p_date date,p_mode text,p_items jsonb) returns uuid language plpgsql security definer set search_path='' as $$
declare s record; p record; old public.purchase_invoices%rowtype; x jsonb; lines jsonb:='[]'; q numeric; cost numeric; rate numeric; gross numeric; tax numeric; a numeric:=0; cg numeric:=0; sg numeric:=0; ig numeric:=0;
begin
 if auth.uid() is null or public.can_purchase(p_org) is not true then raise exception 'Purchase access denied'; end if;
 if p_request is null or p_supplier is null or p_reference is null or length(trim(p_reference)) not between 1 and 100 or p_date is null or p_date>(now() at time zone 'Asia/Kolkata')::date or p_mode is null or p_mode not in ('none','intra','inter') or jsonb_typeof(p_items) is distinct from 'array' then raise exception 'Invalid purchase'; end if;
 if jsonb_array_length(p_items) not between 1 and 100 then raise exception 'Invalid items'; end if;
 perform pg_advisory_xact_lock(hashtextextended(p_org::text,0));
 select * into old from public.purchase_invoices where id=p_request and organization_id=p_org;
 if found then if old.supplier_id=p_supplier and old.supplier_reference=trim(p_reference) and old.invoice_date=p_date and old.tax_mode=p_mode and old.request_items=p_items then return old.id; end if; raise exception 'Request ID already used for different purchase'; end if;
 select * into s from public.suppliers where organization_id=p_org and id=p_supplier and not archived for share;
 if not found then raise exception 'Supplier unavailable'; end if;
 if p_mode<>'none' and (s.gstin='' or not exists(select 1 from public.organizations where id=p_org and gstin ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][A-Z0-9]Z[A-Z0-9]$')) then raise exception 'Configure supplier and business GSTIN first'; end if;
 for x in select value from jsonb_array_elements(p_items) order by value->>'product_id' loop
 q:=(x->>'quantity')::numeric; cost:=(x->>'cost')::numeric;
 if q is null or cost is null or q::text in ('NaN','Infinity','-Infinity') or cost::text in ('NaN','Infinity','-Infinity') or q<=0 or q>1000000 or q<>round(q,3) or cost<0 or cost>100000000 or cost<>round(cost,2) then raise exception 'Invalid quantity or cost'; end if;
 select * into p from public.inventory_products where organization_id=p_org and id=(x->>'product_id')::uuid and not archived for update;
 if not found then raise exception 'Product unavailable'; end if;
 rate:=case when p_mode='none' then 0 else p.gst_rate end; gross:=round(q*cost,2); tax:=round(gross*rate/100,2); a:=a+gross;
 if p_mode='intra' then cg:=cg+round(tax/2,2); sg:=sg+tax-round(tax/2,2); elsif p_mode='inter' then ig:=ig+tax; end if;
 insert into public.inventory_movements(organization_id,product_id,quantity,note,created_by,finance_kind,finance_cost) values(p_org,p.id,q,'Purchase '||p_request::text,auth.uid(),'purchase',gross);
 lines:=lines||jsonb_build_array(jsonb_build_object('product_id',p.id,'name',p.name,'sku',p.sku,'hsn',p.hsn,'quantity',q,'cost',cost,'gst_rate',rate,'tax',tax,'total',gross+tax));
 end loop;
 insert into public.purchase_invoices values(p_request,p_org,p_supplier,jsonb_build_object('name',s.name,'gstin',s.gstin,'address',s.address),trim(p_reference),p_date,p_mode,lines,p_items,a,cg,sg,ig,a+cg+sg+ig,now()); return p_request;
end; $$;

create function finance_private.report(o uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare d date; result jsonb;
begin
 if auth.uid() is null or public.can_account(o) is not true then raise exception 'Accounting access denied'; end if;
 select day into d from finance_private.cutovers where org=o;
 if not found then return jsonb_build_object('active',false,'products',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select p.id,p.name,coalesce(sum(m.quantity),0) qty from public.inventory_products p left join public.inventory_movements m on m.product_id=p.id and m.organization_id=p.organization_id where p.organization_id=o group by p.id,p.name having coalesce(sum(m.quantity),0)>0) x)); end if;
 select jsonb_build_object('active',true,'day',d,'journal',coalesce((select jsonb_agg(to_jsonb(j) order by day,source,ref,account) from finance_private.journal j where org=o),'[]'),'stock',coalesce((select jsonb_agg(to_jsonb(x)) from (select p.name,p.id,coalesce(s.qty,0) qty,coalesce(s.value,0) value,coalesce((select sum(m.quantity) from public.inventory_movements m where m.organization_id=o and m.product_id=p.id),0) actual from public.inventory_products p left join finance_private.stock s on s.org=o and s.product=p.id where p.organization_id=o) x),'[]')) into result;
 return result;
end $$;
revoke all on all functions in schema finance_private from public,anon,authenticated;
grant execute on function finance_private.activate(uuid,jsonb,jsonb),finance_private.report(uuid) to authenticated;
create function public.finance_activate(p_org uuid,p_balances jsonb,p_costs jsonb) returns void language sql security invoker set search_path='' as $$ select finance_private.activate(p_org,p_balances,p_costs) $$;
create function public.finance_report(p_org uuid) returns jsonb language sql security invoker set search_path='' as $$ select finance_private.report(p_org) $$;
revoke all on function public.finance_activate(uuid,jsonb,jsonb),public.finance_report(uuid) from public,anon;
grant execute on function public.finance_activate(uuid,jsonb,jsonb),public.finance_report(uuid) to authenticated;
commit;
