# PASALHO release acceptance gates

Status: **NOT APPROVED FOR CUSTOMER ORDERS**. A successful web build alone is not a verified checkout.

## Audit update — 2026-11-30

The backend currently responds to `/api/public/checkout-status` with
`{"enabled":false}`. Flutter reads that status and also requires an explicit
`APP_CHECKOUT_CERTIFIED=true` build define before showing checkout. It checks
again before submitting. A failed status request keeps ordering closed. The
backend's `/api/checkout/cod` route enforces its own switch.

Native OTP uses the backend's `client: APP` response and an app token kept in
secure storage. The app no longer copies HttpOnly cookies or constructs Cookie
headers. Browser OTP sign-in is closed pending a tested same-origin session and
CSRF implementation. The web catalogue uses a same-origin `/api` rewrite in
`vercel.json`. The preview proxy and SPA route have been verified over HTTPS.

The fabricated offline catalogue was removed. When the API fails, the app
shows no products or prices. The pre-launch home links to the approved free
founding membership form, https://tally.so/r/larWB6.

### Release blockers by severity

- **P0:** The Flutter checkout request is incompatible with the current backend
  contract. `/api/checkout/cod` requires `signed_quote_token`, and delivery
  also requires a saved `address_id`. The app supplies neither. Do not enable
  `APP_CHECKOUT_CERTIFIED` until the signed quote and address flow is implemented
  and tested against a production-equivalent backend.
- **P0:** Browser OTP, HttpOnly session, CSRF and customer isolation have not
  been verified. Browser sign-in remains closed.
- **P0:** Real Nepal OTP delivery, COD pickup and delivery, duplicate order
  protection after lost responses, inventory deduction and cash recovery have
  not been verified end to end. Customer ordering remains disabled.
- **P0:** The public backend currently exposes a published product whose
  description says `Test catalog / stock import`. An operator must confirm or
  replace all published products, prices, stock and store information before
  the catalogue is promoted for customers.
- **P1:** The preview's `/api` rewrite, SPA fallback, manifest and public
  catalogue responded correctly. Browser rendering, mobile layout and founding
  form navigation still require human/device verification. The direct Render
  response allowed a different Origin than this Flutter web domain.
- **P1:** Android/iOS launcher artwork is generated. Final application/bundle
  identifiers, signing ownership, privacy/support disclosures and device tests
  require approval and evidence.
- **P2:** Automated tests cover the pre-launch gate and native token contract,
  but not real browser sessions, devices, or production-equivalent checkout.
- **P2:** Nepali localization scaffolding, Asia/Kathmandu order-time display,
  image performance and slow-network behavior have not been verified.
- **P3:** Internal legacy class/package identifiers remain until the final
  application IDs and migration impact are confirmed.

### Verification record

- `flutter pub get`: passed on 2026-11-30.
- `dart format --output=none --set-exit-if-changed lib test`: passed.
- `flutter analyze --no-pub`: passed with no issues.
- `flutter test --no-pub`: 29 passed.
- `flutter build web --release --no-pub`: passed; JavaScript build only. The
  WASM dry run warns that `flutter_secure_storage_web` uses legacy web imports.
- `flutter build apk --debug --no-pub`: passed from a clean checkout of commit
  `5a90efc` on D: with local `kotlin.incremental=false`. The initial C: attempt
  failed for lack of disk space, and a junction-based retry failed in CMake.
  APK SHA-256: `840B98D6B58461DA13649F683DEE57DB2302ACC04A4646A5E8243BD47D4ECFEE`.
  Android `aapt` reports label `PASALHO`, package
  `com.novamart.modern_trade_flutter`, min SDK 24 and target SDK 36.
- Preview deployment for `5a90efc` is READY at
  https://modern-trade-pluefcap3-pramod-kcs-projects.vercel.app/ (protected
  by Vercel Authentication). Root, `/manifest.json`, `/api/public/products`,
  `/api/public/checkout-status` (`enabled:false`), and an SPA deep route returned
  HTTP 200 through the authenticated fetch tool.
- The existing public URL https://modern-trade-app.vercel.app returned HTTP 200
  with title `NOVA MART`; it has **not** been updated to this PR.
- Backend https://storesync-backend-dg8z.onrender.com/api/health returned
  `{"status":"ok"}`. The approved Tally form returned HTTP 200.
- GitHub [Flutter quality run 36](https://github.com/surkhettimes05-boop/modern-trade-app/actions/runs/46464942112)
  passed all steps for code commit `5a90efc`, including the debug APK compile.
- iOS build, signed AAB, physical device and real OTP/COD tests: not run.

## Implemented on this branch
- Replace prominent NOVA MART identifiers in Flutter app shell, marketing hero, web HTML and manifest with PASALHO.
- Extend GitHub quality workflow to compile Flutter web in addition to analysis, tests and a debug Android APK.

## Required before public checkout
- [ ] Verify the deployed backend's production health, migrations, Redis, logging and backup/restore procedure.
- [ ] Ensure actual PASALHO store, inventory, opening dates and delivery zones are configured; no fictitious availability or promotional pricing.
- [ ] Test OTP delivery to real Nepal phone numbers, with invalid, expired, reused and rate-limited cases.
- [ ] Validate Android and iOS authentication with real backend and devices. Implement and test browser HttpOnly cookie, SameSite and CSRF handling through the same-origin proxy before opening browser sign-in.
- [ ] Complete COD delivery and pickup orders on a production-equivalent backend, verify server-authoritative stock and price checks, idempotent retries, order history, cancellation and shift/cash reconciliation.
- [ ] Run tests for denial of cross-customer address access, CSRF, session expiry and logout.
- [ ] Verify web deployment is accessible to intended audience; resolve Vercel deployment protection only after checkout remains disabled or is certified.
- [ ] Replace generated icons, finalize app IDs, and audit support, policies, company identity and Nepal legal compliance.
- [ ] Obtain secure signing configuration and device-test release AAB; separately prepare iOS signing, TestFlight review and privacy disclosures.
- [ ] Record release evidence (commit SHA, CI results, real device/browser runs, live backend URLs, responsible reviewer) before approving public ordering.

Do not enable online ordering or promote this branch merely because the web app builds.
