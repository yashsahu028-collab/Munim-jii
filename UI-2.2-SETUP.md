# UI 2.2
Copy your existing .env.local into the extracted project. No database migration or Edge Function changes. Run npm ci, npm run build, npm run preview to compare production performance with npm run dev. Keep UI 2.1 as backup.

## Tests
1. Select an existing product in Barcode Management, generate a QR code, save, refresh and confirm the code persists. Print saved label; scan with a QR-capable keyboard scanner into Billing and press Enter. Check the correct product appears. Test duplicate rejection and disabled module access. Existing linear barcode text remains usable in Billing; this update renders QR only.
2. Open existing paid and unpaid invoices, check totals, GST and customer/business details, print A4 and 80mm and verify no sidebar or other content is printed. Test long invoices and notes.
3. In Chrome DevTools Network, compare initial load and module navigation on production preview before and after update. Record slow RPC requests and response sizes. Lazy loading reduces initial JS, but first module visit requires a chunk fetch. No measured speedup is claimed. Authorization polling remains unchanged.
4. Verify GST, accounting, admin and business switching still work.

Local npm ci offline failed because yaml@2.9.1 was not cached. Browser and production build not verified. QR implementation vendored from npm's qrcode-terminal QRCode implementation (Kazuhiko Arase, MIT); ASCII codes only. No camera scanning or linear barcode rendering in this update.
