# Phase 4.5 consolidated cutover update — staging candidate

Based on the uploaded Phase 4.5.1 source (source comparison showed only Accounting.tsx and new preview files differed). No live database changes were made. Back up your existing project and database. Test on a separate Supabase project with the earlier migrations through 202612160009 already applied. Run only 202612160011_financial_cutover.sql; 202612160010 is the optional old preview migration and is not required. If already applied, leave it in place. Do not rerun 011 after success.

Copy your existing staging .env.local into the extracted folder, then npm ci, npm run build, npm run dev. Open Accounting. The legacy opening balances and journal remain visible for reference, but are not authoritative after cutover. The new ledger is separate. Do not enter opening balances again in the legacy form.

Activation is irreversible through the UI. Stop other users from posting during activation. Verify actual cash, bank, fixed assets, loans, GST input/output balances and each current stock unit cost. Enter zero explicitly where applicable. Existing unpaid invoices become aggregate opening receivables/payables; external party balances are not supported. Capital is calculated as the residual. Activation starts today, not a historical date. Prior transactions are retained but excluded from the new ledger except outstanding balances and verified inventory. Manual positive stock movements are blocked after activation; use purchase invoices. Manual negative movements are stock loss. All noncash payment methods are assumed bank movements; GST input eligibility and bank statement reconciliation require separate verification.

## Staging acceptance tests
1. Run migration and structural checks in supabase/tests/finance_cutover_readonly.sql. Confirm build succeeds.
2. Create test business, add 10 units at verified opening cost ₹320; enter cash ₹10,000 and other opening balances zero. Activate. Inventory ₹3,200, equity ₹13,200, profit zero.
3. Purchase 10 units at ₹400, no GST. Inventory ₹7,200, payable ₹4,000, average ₹360.
4. Sell 2 units at ₹500, no GST. Revenue ₹1,000, COGS ₹720, gross profit ₹280, stock 18 worth ₹6,480.
5. Receive ₹1,000 cash. Operating cash flow ₹1,000, receivable zero.
6. Pay supplier ₹500 bank; operating cash flow ₹500 net. Record actual bank opening sufficient to avoid negative bank if desired.
7. Change product master purchase price; past COGS must not change. Purchase multiple lines of same product and verify stock value.
8. Record cash-to-bank transfer; total cash flow unchanged. Record fixed asset purchase and capital contribution; investing and financing classifications correct.
9. Try manual positive stock adjustment and backdated purchase/voucher before cutoff; expect rejection and no partial stock or journal entries.
10. Refresh reports, verify balance sheet and inventory reconciliation, filter dates and export CSV.
11. Disable billing module while accounting remains enabled; historical cutover reports should still include existing entries. Test second tenant cannot call finance_report or finance_activate for first tenant; anonymous denied. Try inserting finance_kind/finance_cost directly as authenticated; expect permission denied.
12. Test concurrent activation/transactions and retry deadlocks; verify no duplicated ledger. Test pre-cutover invoice payment after activation. Test rollback on insufficient stock and duplicate requests.

Local tests: node tests/finalFinance.mjs (7 assertions), node tests/costing.mjs (5 legacy preview assertions). SQL execution and frontend build not verified in author environment (npm cache missing yaml 2.9.1; no local PostgreSQL or Supabase CLI). No production deployment. The new report aggregates a server-returned ledger in the browser, not server-side totals; large datasets need pagination/aggregation and numeric range validation. Legacy dashboard stock valuation and legacy trial balance are not replaced. No external party opening balances, bank statement import/reconciliation, returns or GST compliance audit. Do not use for statutory reporting until verified.
