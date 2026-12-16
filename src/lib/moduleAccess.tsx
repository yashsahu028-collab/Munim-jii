import { useEffect, useState, type ReactNode } from "react";
import { supabase } from "./supabase";

export type EnabledModule = {
  module_key: string;
  name: string;
  description: string;
  category: string;
  sort_order: number;
};

/** Source the business sidebar from persisted permissions, not hard-coded flags. */
export async function getEnabledModules(organizationId: string): Promise<EnabledModule[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from("module_catalog")
    .select("module_key,name,description,category,sort_order,organization_module_permissions!inner(is_enabled,organization_id)")
    .eq("organization_module_permissions.organization_id", organizationId)
    .eq("organization_module_permissions.is_enabled", true)
    .order("sort_order");
  if (error) throw error;
  return (data ?? []).map(({ module_key, name, description, category, sort_order }) => ({
    module_key, name, description, category, sort_order,
  }));
}

export async function canAccessModule(organizationId: string, moduleKey: string): Promise<boolean> {
  if (!supabase) return false;
  const { data, error } = await supabase.rpc("has_org_module", {
    p_organization_id: organizationId,
    p_module_key: moduleKey,
  });
  if (error) throw error;
  return data === true;
}

/** Wrap every module route with this guard; database RLS remains the security boundary. */
export function ModuleGate({
  organizationId,
  moduleKey,
  children,
}: {
  organizationId: string;
  moduleKey: string;
  children: ReactNode;
}) {
  const [allowed, setAllowed] = useState<boolean | null>(null);
  useEffect(() => {
    let active = true;
    canAccessModule(organizationId, moduleKey)
      .then((value) => active && setAllowed(value))
      .catch(() => active && setAllowed(false));
    return () => { active = false; };
  }, [organizationId, moduleKey]);

  if (allowed === null) return <div className="module-route-loading">Checking access…</div>;
  if (!allowed) return <div className="module-route-denied">This module is not enabled for this business. Contact your Munim-jii administrator.</div>;
  return <>{children}</>;
}
