# Analytics and staff update
Back up the current UI 2.2 folder and database. Test on staging. Apply only 202612160015_analytics_staff.sql after all previous migrations through 014. Copy your existing .env.local privately. Run npm ci, npm run build, then npm run preview. Enable Advanced Analytics, Billing, Inventory and Employee Management for the test business. Purchase totals also require Purchase and Supplier access.

Acceptance tests:
1. SQL migration and production build succeed.
2. Analytics date range matches invoice totals and collections, including empty dates and no sales.
3. Top products match invoice line totals; purchases match purchase dates. Disable purchase access and verify unavailable rather than zero.
4. Disable analytics and verify RPC access denied; test a second business and staff/non-owner access.
5. Add and edit employee, deactivate/reactivate, mark attendance and change date; verify persistence and counts.
6. Compare browser Network requests and transferred bytes with UI 2.2; analytics uses one aggregate RPC, hidden workspace tabs skip periodic polling. No measured speed claim.
7. Regression test billing, GST, accounting and QR.

Limitations: staff directory only, no staff login or permissions; analytics is invoice-based, not profit or forecasting. No live migration or build verified here. Supabase CLI unavailable; migration named manually. Current Supabase changelog/docs not verified. Existing source RLS remains authoritative. No new dependencies.
