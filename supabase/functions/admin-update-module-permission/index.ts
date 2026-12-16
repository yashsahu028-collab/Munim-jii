import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return respond({ error: "Method not allowed" }, 405);
  try {
    const url = Deno.env.get("SUPABASE_URL")!;
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const authorization = req.headers.get("Authorization");
    if (!authorization) return respond({ error: "Missing authorization" }, 401);

    const authClient = createClient(url, anonKey, {
      global: { headers: { Authorization: authorization } },
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: { user }, error: authError } = await authClient.auth.getUser();
    if (authError || !user) return respond({ error: "Unauthenticated" }, 401);
    if (user.app_metadata?.role !== "super_admin") return respond({ error: "Platform administrator access required" }, 403);

    const body = await req.json();
    const organizationId = String(body.organization_id ?? "");
    const moduleKey = String(body.module_key ?? "");
    const isEnabled = body.is_enabled;
    if (!/^[0-9a-f-]{36}$/i.test(organizationId) || !/^[a-z][a-z0-9_]{1,63}$/.test(moduleKey) || typeof isEnabled !== "boolean") {
      return respond({ error: "organization_id, module_key and boolean is_enabled are required" }, 400);
    }

    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    const { data: moduleRow, error: moduleError } = await admin.from("module_catalog").select("module_key,name").eq("module_key", moduleKey).maybeSingle();
    if (moduleError || !moduleRow) return respond({ error: "Unknown module" }, 404);
    const { data: org, error: orgError } = await admin.from("organizations").select("id,name").eq("id", organizationId).maybeSingle();
    if (orgError || !org) return respond({ error: "Business not found" }, 404);

    const { data, error } = await admin.from("organization_module_permissions").upsert({
      organization_id: organizationId, module_key: moduleKey, is_enabled: isEnabled,
      updated_by: user.id, updated_at: new Date().toISOString(),
    }, { onConflict: "organization_id,module_key" }).select("organization_id,module_key,is_enabled,updated_at").single();
    if (error) throw error;

    const { error: auditError } = await admin.from("platform_audit_logs").insert({
      actor_user_id: user.id, action: isEnabled ? "module.enabled" : "module.disabled",
      target_type: "organization_module_permission", target_id: organizationId,
      metadata: { organization_name: org.name, module_key: moduleKey, module_name: moduleRow.name, is_enabled: isEnabled },
    });
    if (auditError) throw auditError;
    return respond({ permission: data }, 200);
  } catch (error) {
    console.error("module permission update failed", error);
    return respond({ error: error instanceof Error ? error.message : "Unexpected server error" }, 500);
  }
});

function respond(body: unknown, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}
