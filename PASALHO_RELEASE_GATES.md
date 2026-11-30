# PASALHO release acceptance gates

Status: **NOT APPROVED FOR CUSTOMER ORDERS**. A successful web build alone is not a verified checkout.

## Implemented on this branch
- Replace prominent NOVA MART identifiers in Flutter app shell, marketing hero, web HTML and manifest with PASALHO.
- Extend GitHub quality workflow to compile Flutter web in addition to analysis, tests and a debug Android APK.

## Required before public checkout
- [ ] Verify the deployed backend's production health, migrations, Redis, logging and backup/restore procedure.
- [ ] Ensure actual PASALHO store, inventory, opening dates and delivery zones are configured; no fictitious availability or promotional pricing.
- [ ] Test OTP delivery to real Nepal phone numbers, with invalid, expired, reused and rate-limited cases.
- [ ] Validate Android, iOS **and web** authentication with real backend. In particular, the web API client manually sets a Cookie header, which browsers restrict. Design and test a secure same-origin/BFF or standards-compliant cross-origin session flow rather than claiming browser checkout works.
- [ ] Complete COD delivery and pickup orders on a production-equivalent backend, verify server-authoritative stock and price checks, idempotent retries, order history, cancellation and shift/cash reconciliation.
- [ ] Run tests for denial of cross-customer address access, CSRF, session expiry and logout.
- [ ] Verify web deployment is accessible to intended audience; resolve Vercel deployment protection only after checkout remains disabled or is certified.
- [ ] Replace generated icons and any remaining NOVA MART names/assets, and audit support, policies, company identity and Nepal legal compliance.
- [ ] Obtain secure signing configuration and device-test release AAB; separately prepare iOS signing, TestFlight review and privacy disclosures.
- [ ] Record release evidence (commit SHA, CI results, real device/browser runs, live backend URLs, responsible reviewer) before approving public ordering.

Do not enable online ordering or promote this branch merely because the web app builds.
