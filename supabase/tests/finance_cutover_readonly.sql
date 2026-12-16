select schemaname,tablename,rowsecurity from pg_tables where schemaname='finance_private' order by tablename;
select trigger_name,event_object_table from information_schema.triggers where trigger_name in ('finance_post','finance_cost_movement') order by event_object_table;
select has_column_privilege('authenticated','public.inventory_movements','finance_kind','INSERT') as client_can_set_kind,has_column_privilege('authenticated','public.inventory_movements','finance_cost','INSERT') as client_can_set_cost;
select has_function_privilege('anon','public.finance_report(uuid)','EXECUTE') as anon_can_report,has_function_privilege('anon','public.finance_activate(uuid,jsonb,jsonb)','EXECUTE') as anon_can_activate;
-- Expected: four RLS-enabled tables, six triggers, all four privilege booleans false.
