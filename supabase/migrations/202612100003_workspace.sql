create or replace function public.get_my_workspaces()
returns table (organization_id uuid,business_name text,slug text,business_type text,logo_url text,gstin text,business_email text,business_phone text,business_address jsonb,organization_status public.organization_status,subscription_status public.subscription_status,member_role public.membership_role,enabled_modules jsonb)
language sql stable security invoker set search_path=public as $$
select o.id,o.name,o.slug,o.business_type,o.logo_url,o.gstin,o.email,o.phone,o.address,o.status,o.subscription_status,m.role,
coalesce((select jsonb_agg(jsonb_build_object('module_key',c.module_key,'name',c.name,'description',c.description,'category',c.category,'sort_order',c.sort_order) order by c.sort_order) from public.organization_module_permissions p join public.module_catalog c on c.module_key=p.module_key where p.organization_id=o.id and p.is_enabled),'[]'::jsonb)
from public.organization_members m join public.organizations o on o.id=m.organization_id where m.user_id=(select auth.uid()) and m.is_active and o.status<>'suspended' and coalesce((select auth.jwt()->>'is_anonymous')::boolean,false)=false order by o.name;
$$;
revoke all on function public.get_my_workspaces() from public,anon;
grant execute on function public.get_my_workspaces() to authenticated;
-- Platform-controlled fields must not be writable by tenant owners.
drop policy if exists organization_update_owner_or_platform_admin on public.organizations;
create policy organization_update_owner_or_platform_admin on public.organizations for update to authenticated using ((select auth.jwt()->'app_metadata'->>'role')='super_admin') with check ((select auth.jwt()->'app_metadata'->>'role')='super_admin');
