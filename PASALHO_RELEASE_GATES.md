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
`vercel.json`; preview verification is still required.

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
- **P1:** Preview deployment must verify the Vercel `/api` rewrite, SPA fallback,
  public catalogue, founding form link and mobile layout. The previous direct
  Render response allowed a different Origin than this Flutter web domain.
- **P1:** Android/iOS launcher artwork is generated. Final application/bundle
  identifiers, signing ownership, privacy/support disclosures and device tests
  require approval and evidence.
- **P2:** Automated tests cover the pre-launch gate and native token contract,
  but not real browser sessions, devices, or production-equivalent checkout.
- **P3:** Internal legacy class/package identifiers remain until the final
  application IDs and migration impact are confirmed.

### Verification record

- `flutter pub get`: passed on 2026-11-30.
- `flutter analyze`: passed before the final web proxy and account copy edits;
  rerun for the final commit.
- `flutter test --no-pub`: 27 passed before the latest tests were added; rerun.
- `flutter build web --release --no-pub`: passed before the same-origin API
  change; rerun for the final commit.
- `flutter build apk --debug --no-pub`: in progress at the time of this update.
- iOS build, signed AAB, physical device and real OTP/COD tests: not run.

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
