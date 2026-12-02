# PASALHO release gates

Status on 2026-12-02: **pre-launch only; customer ordering is not approved**.
Keep the backend order switch closed, `APP_CHECKOUT_CERTIFIED=false`, and
`WEB_AUTH_CERTIFIED=false` until the relevant gates below have recorded
production-equivalent evidence. Do not promote a preview on the strength of a
successful build alone.

## Implemented in draft PR #13

- Customer-facing PASALHO copy, pre-launch notices, and the approved free
  founding membership link: https://tally.so/r/larWB6.
- Published API catalogue with no fabricated offline products or prices.
- Fail-closed checkout status read from `/api/public/checkout-status`, plus an
  explicit build certification flag and a backend order switch.
- Native APP session token stored in secure storage. Browser sign-in stays
  disabled until its HttpOnly cookie, same-origin proxy and CSRF flow is tested.
- Client checkout code that requests a signed pricing quote, saves a delivery
  address, validates fulfillment-store assignment and looks up an uncertain
  order attempt before retrying. This code has unit tests but no real COD
  certification.
- Same-origin web API rewrite and SPA fallback on Vercel.
- PASALHO branding drawn from the existing website icon. Android and iOS bundle
  IDs have been set to `com.pasalho.app` at the owner's request.

## Release blockers

### P0: customer safety and financial correctness

- Verify OTP delivery to real Nepal phones, including invalid, expired, reused,
  rate-limited and logout/expired-session cases on Android and iOS.
- Execute pickup and delivery COD orders against a production-equivalent
  database. Confirm signed quote/customer/store binding, authoritative totals,
  stock deduction, delivery areas, order history, cancellation and cash/shift
  recovery.
- Prove a lost response and repeated request with the same idempotency key
  return one original order, with no duplicate stock or cash movement.
- Test cross-customer address and order isolation, expired quotes, stock and
  price changes, and timeout recovery.
- Have the store operator confirm or replace every published product, price,
  stock value, store and service area. A product labelled
  `Test catalog / stock import` was observed in the public API.

### P1: release identity, security and operations

- The owner reports having both Google Play and Apple developer accounts.
  Confirm `com.pasalho.app` is reserved in each console and connect signing
  securely in Codemagic. Changing an existing published app ID would create a
  different app.
- Implement and test browser cookie forwarding, SameSite and CSRF rejection
  before enabling browser OTP. Keep `WEB_AUTH_CERTIFIED=false` meanwhile.
- Supply an approved privacy-policy URL, terms and store-listing disclosures.
  The owner confirmed +977 9822403262 as the support number; the app shows it.
  The website privacy and terms pages explicitly identify themselves as drafts.
- Run the generated iOS AppIcon size check, then signed iOS and Android
  release builds. Install them on devices and test their actual backend
  connection. The iOS icon exporter is configured but its CI and Codemagic
  runs must be recorded before release. The Codemagic signing group has a legacy
  internal name and must contain operator-owned secrets.
- Verify migrations, Redis, logging, backup/restore and operational recovery
  on the deployed backend.
- Review mobile and desktop rendering, membership-form navigation, and web
  deployment protection before any public promotion.

### P2/P3

- P2: Check slow-network image loading and startup, Nepal time display and
  Nepali localization architecture.
- P3: Rename remaining internal legacy package and Codemagic group identifiers
  only after their migration impact is confirmed.

## Evidence recorded before this branding update

- [Flutter quality run 60](https://github.com/surkhettimes05-boop/modern-trade-app/actions/runs/46712999616)
  passed for commit `b2dcdcddb6dbc8503bbaf26a15fff23ed2d18a27`.
- The protected [Vercel preview](https://modern-trade-i9ipffrg5-pramod-kcs-projects.vercel.app/)
  for that commit was READY. Its public checkout-status route returned
  `{"enabled":false}` on 2026-12-02.
- No real OTP, COD order, signed release, iOS build or public promotion has
  been verified in this record.

After the branding and icon-export commits, record their CI runs, preview URL,
Codemagic iOS build result and device/build evidence here. Only the business owner and release reviewers should
approve the final switch to customer ordering.
