begin;
-- Invoker aggregation preserves all existing source RLS policies.
create function public.business_analytics(p_org uuid,p_from date,p_to date) returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare result jsonb; lo timestamptz; hi timestamptz;
begin
 if public.can_business_tool(p_org,'advanced_analytics') is not true or public.can_bill(p_org) is not true then raise exception 'Analytics and billing access required'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>365 then raise exception 'Select up to 366 days'; end if;
 lo:=p_from::timestamp at time zone 'Asia/Kolkata'; hi:=(p_to+1)::timestamp at time zone 'Asia/Kolkata';
 with sales as (select id,created_at,total,items from public.sales_invoices where organization_id=p_org and created_at>=lo and created_at<hi),
 daily as (select (created_at at time zone 'Asia/Kolkata')::date as day,sum(total) as sales from sales group by 1),
 receipts as (select (created_at at time zone 'Asia/Kolkata')::date as day,sum(amount) as received from public.invoice_payments where organization_id=p_org and created_at>=lo and created_at<hi group by 1),
 products as (select x->>'product_id' as id,max(x->>'name') as name,sum((x->>'quantity')::numeric) as quantity,sum((x->>'total')::numeric) as revenue from sales cross join lateral jsonb_array_elements(items) x group by 1 order by revenue desc, id limit 20)
 select jsonb_build_object('sales',coalesce((select sum(total) from sales),0),'count',(select count(*) from sales),'received',coalesce((select sum(received) from receipts),0),'purchases',case when public.can_purchase(p_org) then (select coalesce(sum(total),0) from public.purchase_invoices where organization_id=p_org and invoice_date between p_from and p_to) else null end,'daily',(select coalesce(jsonb_agg(jsonb_build_object('day',d::date,'sales',coalesce(s.sales,0),'received',coalesce(r.received,0)) order by d),'[]'::jsonb) from generate_series(p_from::timestamp,p_to::timestamp,interval '1 day') d left join daily s on s.day=d::date left join receipts r on r.day=d::date),'products',(select coalesce(jsonb_agg(to_jsonb(p) order by p.revenue desc,p.id),'[]'::jsonb) from products p)) into result;
 return result;
end; $$;
revoke all on function public.business_analytics(uuid,date,date) from public,anon;
grant execute on function public.business_analytics(uuid,date,date) to authenticated;
grant update(name,job_title) on public.employee_directory to authenticated;
create index if not exists employee_directory_org_name_idx on public.employee_directory(organization_id,name,id);
create index if not exists employee_attendance_org_day_idx on public.employee_attendance(organization_id,day,employee_id);
create index if not exists purchases_org_invoice_date_idx on public.purchase_invoices(organization_id,invoice_date);
commit;
