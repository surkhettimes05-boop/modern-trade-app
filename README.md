# PASALHO Flutter app

Android, iOS and web customer app for PASALHO in Birendranagar, Surkhet. This project is
isolated from the existing Next.js website and reuses the existing Fastify API.

**Launch status: pre-launch only. Customer ordering is not approved.** The app
checks `/api/public/checkout-status`, and checkout also requires an explicit
`APP_CHECKOUT_CERTIFIED=true` build define. The backend rejects COD orders while
its order switch is closed. Keep both switches closed until the release gates in
`PASALHO_RELEASE_GATES.md` are independently verified.

## Implemented customer flow

- PASALHO home, published categories, live catalog, search, filters and sorting
- Product details, store selection and persistent local cart
- Native Nepal mobile OTP authentication with an app session token in secure storage
- Delivery or pickup and cash-on-delivery checkout screens remain disabled.
  The client now requests a signed quote, saves a delivery address, and checks
  uncertain order attempts before retrying. These flows still require real
  backend and device verification before customer ordering can open.
- Customer order history, saved addresses and loyalty summary/history
- Help/FAQ, privacy and terms screens
- Responsive phone/tablet product grids; failed catalog requests show an error
  without fabricated products or prices

The app uses the established PASALHO icon from the website for its in-app logo,
web install artwork, Android launcher and iOS launch screen. The iOS AppIcon catalogue is generated from the same source by
`scripts/generate-ios-icons.py` during the Codemagic iOS build check. A signed
IPA and App Store listing still require operator-owned Apple credentials and
release review.

The admin, staff, POS and operations products remain web-only.

## API configuration

The native default points to the deployed Render backend:

```text
https://storesync-backend-dg8z.onrender.com
```

Flutter Web always calls its own origin at `/api/...`; `vercel.json` proxies that
path to the existing Render backend. This avoids the live CORS mismatch for public
browsing. The proxy was verified on a protected Vercel preview for commit
`5a90efc`. Native builds can override their API URL at run or build time:

Vercel, GitHub Actions and Codemagic pin Flutter `3.47.7` for repeatable builds.

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3001
flutter build apk --release --dart-define=API_BASE_URL=https://api.example.com
```

Use HTTPS for every production build. A physical phone must use a network URL
that can reach the backend; `localhost` on the phone is the phone itself.

## Run locally

Start the existing backend first, following the repository root README. Then:

```powershell
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3001
```

### Browser preview

Build and serve the Flutter app locally:

```powershell
flutter build web --release
py -3 -m http.server 52123 --bind 127.0.0.1 --directory build\web
```

Then open `http://127.0.0.1:52123`. A plain local static server does not proxy
`/api`; use a local reverse proxy for live web API testing. Without it, the app
shows an unavailable catalogue and ordering stays closed.

If the API is unreachable, the app shows no products and keeps ordering closed.

## Authentication compatibility

Native OTP verification requests `client: APP` and stores the returned app token
in platform secure storage. Protected requests use `Authorization: Bearer`.
Legacy copied cookie values are deleted during native session restore. Browser
sign-in is closed until a same-origin HttpOnly cookie and CSRF flow is implemented
and tested; the app never manually sets browser Cookie headers or stores browser
session tokens in localStorage.

## Release checklist

1. Confirm ownership of the PASALHO brand icon, sourced from the existing website.
2. Reserve and confirm `com.pasalho.app` in Play Console and Apple Developer.
3. Configure the production HTTPS API URL with `--dart-define`.
4. Confirm the approved support number, +977 9822403262. Provide reviewed
   privacy and terms URLs through Dart defines before publication.
5. Confirm store listing privacy disclosures and screenshots.
6. Run `flutter analyze`, `flutter test`, and physical-device checkout tests.
7. Run the Codemagic iOS unsigned build check, then build a signed Android App
   Bundle and iOS archive with the operator-owned signing accounts.

### Required release configuration

Codemagic currently expects the existing secured `nova_mart_android_signing` variable group (legacy internal name) containing
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, and
`ANDROID_KEY_PASSWORD`. Set `API_BASE_URL` to the production HTTPS API. The app defaults to the approved support number +977 9822403262;
`SUPPORT_PHONE` can override it. `PRIVACY_POLICY_URL` and `TERMS_URL` enable
external policy actions only after those pages are approved. No signing value belongs in source control.

Prices are parsed from numeric or string API values and totals use integer paisa
internally. This supports decimal prices while avoiding floating-point total drift.
The API remains authoritative for price, stock, and quantity validation.

## Important pilot constraints

- Active country: Nepal (`NP`)
- Currency: Nepalese rupee (`NPR`)
- Customer phones: Nepal mobile numbers
- Planned checkout: cash on delivery / cash at pickup, pending live certification
- eSewa, Khalti, Fonepay and card payments remain excluded until the backend
  integrations are production-certified.
