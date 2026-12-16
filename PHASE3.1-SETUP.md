# Phase 3.1 setup
1. Keep your existing .env.local in the new folder. Never use a service-role key in Vite.
2. In the existing Munim-jii Supabase SQL Editor, review and run only supabase/migrations/202612150001_business_settings.sql once. Do not rerun earlier migrations.
3. npm ci; npm run build; npm run dev.
4. Log in as Sharma owner, open Business settings, save a test profile and invoice preferences. Refresh and confirm persistence. Repeat as Gupta owner; verify independent values. Test that staff cannot edit and suspended tenants cannot update settings. Verify direct API attempts to modify status or another tenant are rejected.
Logo uses HTTPS URL, not file upload. Invoice preferences are stored but invoice generation is not implemented. Profile and invoice settings are saved separately; a partial failure is reported. Address currently uses one line. SMTP remains unresolved. Migration has not been applied or tested against live database. Build was blocked by unavailable dependencies.
