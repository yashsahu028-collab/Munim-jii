# Munim-jii UI/UX 2.0
Single frontend update based on Business Tools. No new database migration or Edge Function deployment is needed if Business Tools is already installed.

## Install
Keep a backup. Extract into a new folder, copy your existing .env.local privately, run npm ci, npm run build, npm run dev. For hosted deployment use your existing Vercel project configuration and deploy the updated source only after acceptance testing.

## Changes
Shared navy/indigo visual system, responsive navigation, improved cards, forms, tables and focus indicators; branded business overview and module icons; current India date on admin dashboard; unmonitored health explicitly labeled; master-cost stock valuation labeled correctly. Existing transaction code, permissions, SQL and functions preserved.

## Acceptance checks
1. Production build succeeds.
2. Admin login, business search, onboarding, module toggles and owner assignment still work.
3. Owner login, business branding, module visibility and disabled routes remain correct.
4. All existing transaction pages, GST, AI, employee, warehouse and barcode pages work.
5. Check desktop and mobile widths (320, 390, 768, 1440 px), sidebar scrolling, keyboard focus, table scrolling and invoice print.
6. Verify no fabricated health or revenue figures in signed-in admin view.

## Verification
Existing costing, finance and GST tests passed (23 assertions). npm ci --offline blocked by uncached yaml@2.9.1. Build, visual browser testing and live deployment not verified. No new backend changes. Existing placeholder features and accounting limitations remain.
