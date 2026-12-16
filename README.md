# Munim-jii — Phase 1 starter

Munim-jii is a multi-tenant business-management SaaS for retail, wholesale, distribution and service businesses.

## Phase 1 scope in this starter

- Modern responsive Super Admin dashboard UI
- Preview mode with sample businesses
- Supabase email/password sign-in
- Live tenant list query for a `super_admin`
- Tenant foundation: profiles, organizations, memberships and platform audit logs
- Row Level Security policies for tenant isolation
- Platform administrator role read from trusted `app_metadata`

## Stack

- React + TypeScript + Vite
- Tailwind CSS
- Supabase Auth + PostgreSQL + RLS
- Vercel deployment target

## Run locally

1. Install Node.js LTS.
2. Extract this project and open the folder in VS Code.
3. Run:

   ```bash
   npm install
   cp .env.example .env.local
   npm run dev
   ```

4. Add your Supabase project URL and **publishable key** to `.env.local`.
5. Apply `supabase/migrations/202612100001_phase1_multi_tenant_foundation.sql` to a dedicated Munim-jii Supabase project after reviewing it.

Do not use the EduPrompt AI Supabase project for this product. Create a separate project after selecting the organization and reviewing any project cost.

## Provisioning the first platform administrator

Do not allow public sign-up to grant platform admin access. Create the admin user through Supabase Auth, then set this user's `app_metadata.role` to `super_admin` using a trusted server-side admin process or Supabase dashboard. Never put a service-role/secret key in the browser.

Example trusted server-side operation (do not run in client code):

```ts
await supabaseAdmin.auth.admin.updateUserById(userId, {
  app_metadata: { role: "super_admin" }
});
```

The user must sign out and sign in again to refresh the JWT claims.

## Tenant onboarding rule

The browser does not get direct INSERT permission on `organizations` or `organization_members`. The next milestone should implement an authenticated Supabase Edge Function that:
1. Verifies the caller's JWT.
2. Checks that the caller is a platform super-admin or an allowed self-onboarding user.
3. Validates the business profile and slug.
4. Creates the organization and its owner membership atomically.
5. Writes a platform audit event.
6. Uses secrets only on the server.

## Current limitations

- Dashboard metrics are sample placeholders in preview mode; they are not live billing/revenue figures.
- Add business, subscriptions, settings and quick actions are UI placeholders.
- No GST filing, invoice, inventory, accounting or Gemini AI functionality is implemented in Phase 1.
- Do not onboard real customer data until tenant policies and the onboarding Edge Function have been tested.

## Suggested next steps

1. Create a dedicated Supabase project for Munim-jii.
2. Apply and verify the migration in that project.
3. Provision the first super-admin safely.
4. Connect the live dashboard and implement secure business onboarding.
5. Add automated RLS isolation tests before inviting pilot businesses.

## Per-business module management (implemented)

The Munim-jii Supabase project is `prdsjqmsgobivsocjtgq` (region `ap-southeast-1`).
The project now contains a module catalogue and a permission row for each module/business pair.
The sample tenant **Sharma Hardware** has been created with all 12 modules enabled.

### Module catalogue

- `billing_invoices` — Billing & Invoices
- `inventory_management` — Inventory Management
- `purchase_management` — Purchase Management
- `accounting` — Accounting
- `gst_reports` — GST Reports
- `customer_management` — Customer Management
- `supplier_management` — Supplier Management
- `ai_assistant` — AI Assistant
- `advanced_analytics` — Advanced Analytics
- `employee_management` — Employee Management
- `multi_warehouse` — Multi-Warehouse
- `barcode_management` — Barcode Management

### Configure and run

1. Copy `.env.example` to `.env.local` (the publishable key is safe for browser use; never put a service-role key in Vite env variables).
2. Run `npm install`, then `npm run dev`.
3. Sign in using a platform administrator account whose trusted Auth `app_metadata.role` is `super_admin`.
4. In the live Businesses list, click the action at the end of the Sharma Hardware row. Enable/disable modules in its configuration page. Each change calls the `admin-update-module-permission` Edge Function and writes an audit log.

The `admin-update-module-permission` Edge Function is deployed with JWT verification enabled. It validates the signed-in user and `app_metadata.role` on the server, then uses the service-role client only inside the function. The browser has SELECT-only access to module permissions.

### Route and database enforcement

Use `getEnabledModules(organizationId)` from `src/lib/moduleAccess.tsx` to build the business sidebar from live Supabase permissions. Use `ModuleGate` around every module route; it calls the database RPC `has_org_module(organization_id, module_key)` and denies the route when the module is off. Do not hard-code a module list as enabled.

**Every tenant-owned table must also enforce the entitlement in RLS.** Example for an inventory table (apply this pattern when that table is created):

```sql
alter table public.inventory_items enable row level security;
create policy "inventory module required for tenant rows"
on public.inventory_items for all to authenticated
using (
  public.has_org_module(organization_id, 'inventory_management')
)
with check (
  public.has_org_module(organization_id, 'inventory_management')
);
```

Use the matching module key for each domain table: billing tables → `billing_invoices`; purchase tables → `purchase_management`; accounting tables → `accounting`; GST tables → `gst_reports`; customer/supplier tables → their respective keys; warehouse tables → `multi_warehouse`; barcode tables → `barcode_management`. For AI/analytics/employee operations implemented as Edge Functions, verify the caller's membership and module entitlement server-side before performing work. Never rely on hidden navigation alone.

The starter does not yet contain the business transaction tables or their domain APIs, so the module entitlement function and reusable route guard are ready, but RLS policies must be attached as those tables are implemented. The sample Sharma Hardware tenant is not yet assigned a business owner/member account. Assign `super_admin` only through trusted Auth app metadata, never user-editable `user_metadata`.
