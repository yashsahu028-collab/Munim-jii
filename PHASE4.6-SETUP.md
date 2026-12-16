# Phase 4.6 — GST reporting (accountant review)
Baseline: tested Phase 4.5 Cutover. Back up source and database; use staging first. Do not apply preview migration. Apply only supabase/migrations/202612160012_gst_reporting.sql to the existing Cutover database. Copy your existing staging .env.local into this folder; npm ci, npm run build, npm run dev. Enable GST Reports, Billing, Inventory, Purchase and Supplier modules for the test business. Sign in as owner/admin and open GST Reports. Existing source RLS is retained; both source permissions are required to avoid partial reports. No transaction writes or accounting changes.

## Acceptance tests
1. Migration succeeds; build succeeds.
2. GST Reports opens for owner/admin; generate date range including known invoices.
3. Compare sales taxable base (subtotal less discount), CGST/SGST/IGST against invoices; purchase base and tax against purchases.
4. Test registered recipient with valid-format GSTIN; B2B candidate. Invalid format flagged; format is not registration verification.
5. Interstate unregistered sale of exactly INR 100000 is B2CS candidate, above is B2CL candidate (from Aug 2024). Confirm actual place of supply manually.
6. HSN groups separate recipient categories, HSN, unit and rate; compare quantity and taxable value with invoice snapshots. Missing HSN flagged.
7. Non-GST mode marked review, not automatically exempt. Purchase tax is unverified, arithmetic difference not payable.
8. Date range excludes outside dates; purchase invoice date and sales IST creation date used. Empty range returns zero. Change range clears old result.
9. Export CSV register and HSN; verify amounts and all rows, including beyond first 100 displayed.
10. Disable GST module: direct route denied and gst_register returns no rows for tenant. Disable purchase or billing dependencies: report must refuse rather than show partial totals.
11. Another business cannot read first business's GST register; test with authenticated identities, not SQL editor postgres role. Staff denied. No anonymous grants.
12. Existing billing, purchases, payments and financial reports still work; compare ledger before/after generating report.

Local: node tests/gst.test.mjs (11 assertions); node tests/costing.mjs; node tests/finalFinance.mjs. SQL and production build not independently verified. npm ci offline failed missing yaml 2.9.1. CLI unavailable; migration filename manually assigned after existing 011. Supabase changelog markdown unavailable; RLS docs reviewed.

## Scope and official references
GST portal GSTR-1 guide https://tutorial.gst.gov.in/userguide/returns/Creation_of_Outward_Supplies_Return_in_GSTR-1.htm ; HSN advisory https://tutorial.gst.gov.in/downloads/news/updated_advisory_hsn_table12_25042025.pdf ; GSTR-3B https://tutorial.gst.gov.in/userguide/returns/Create_and_Submit_GSTR3B.htm ; GSTR-2B https://tutorial.gst.gov.in/userguide/returns/FAQ_gstr2b.htm . HSN 4/6 digit requirements depend on turnover; master validation and UQC mapping not implemented. B2B/B2C classifications provisional, no recorded place of supply, recipient registration status verification, returns, credit notes, cess, reverse charge, exports, exempt/nil distinction, Table 13, GSTR-2B matching or filing JSON. Reports are invoice registers and review summaries, not complete GSTR-1 or GSTR-3B. Date range supports monthly/quarterly/yearly manual selection. Paginated reads are not a transactional snapshot; generate during quiet period. No live database changes made.
