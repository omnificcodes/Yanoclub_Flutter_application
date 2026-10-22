# Production readiness — status and remaining manual steps (22 Oct 2026)

## 1. Android release signing — configured, keystore still needed

`android/app/build.gradle.kts` now reads a release keystore from `android/key.properties` (git-ignored) or from
the environment variables `YANOCLUB_KEYSTORE_PATH`, `YANOCLUB_KEYSTORE_PASSWORD`, `YANOCLUB_KEY_ALIAS`,
`YANOCLUB_KEY_PASSWORD`. When neither is present the release build falls back to the debug key and prints
`YanoClub: no release keystore configured` so a store upload cannot happen by accident.

Manual steps, once, on the machine (or CI) that signs releases:

1. `keytool -genkey -v -keystore ~/yanoclub-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias yanoclub`
2. Copy `android/key.properties.example` to `android/key.properties` and fill in the four values.
3. `flutter build appbundle --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=WEB_BASE_URL=https://yanoclub.com --dart-define=ENV=production`
4. Keep the keystore backed up outside Git. Losing it means the app can never be updated on Play.

The application id is `com.yanoclub.yanoclub_flutter` (iOS bundle `com.yanoclub.yanoclubFlutter`).

## 2. App Links / Universal Links — not implemented, here is why and what is needed

Links such as `https://yanoclub.com/v/{token}` (secure voucher page) and `/r/{code}` (smart links) currently open
the website. That keeps working and must keep working.

Opening them inside the installed app needs three things that do not exist yet, so nothing was added to the
manifests (an unverified intent filter would steal the link and show nothing):

- A backend endpoint the app can call with the voucher `token` (the website resolves it server-side today;
  the mobile API only has `/api/mobile/customer/vouchers/{assignment id}`).
- `https://yanoclub.com/.well-known/assetlinks.json` containing the SHA-256 fingerprint of the **release**
  certificate from step 1 above, and `/.well-known/apple-app-site-association` with the Apple Team ID.
  Neither file exists in the Laravel `public/` folder.
- An in-app route for `/v/:token` that handles expired or malformed tokens and the sign-in-required case.

Recommended order: ship signing first (the fingerprint depends on it), add the two well-known files to the
Laravel repo, add the token endpoint under `/api/mobile/customer/vouchers/by-token/{token}`, then add the
`autoVerify` intent filter and the iOS associated domain. Until then, voucher links open the website.

## 3. Photo CORS in the local preview — development-only

Product photos show a placeholder only when the web build (`localhost:5174`) and the backend (`127.0.0.1:8000`)
are different origins and `/storage/...` files are served without CORS headers. In production the web app and
`/storage` are both on `https://yanoclub.com` (same origin), and native builds are not subject to CORS.
No production change is needed.

Observation for the backend (not changed): `config/cors.php` allows every origin on every path
(`allowed_origins_patterns => ['#.*#']`, `paths => ['*']`). That is wider than the mobile app needs; tightening it
to `api/*` and the known origins is a server-side decision.

## 4. Text scaling

The root clamps text scaling to 0.85–1.3×. `test/text_scale_test.dart` renders the bottom navigation, stat tiles
and a stamp card at 1.3× on a 360px-wide phone and fails on any overflow; the nav bar now grows with the scale.
Trade-off: users with fonts above 1.3× get 1.3×. Raising the ceiling later means extending that test first.

## 5. Analytics — none configured; proposed event plan before adding an SDK

No analytics SDK is present. Recommended minimal plan (no PII, no tokens, no phone numbers):

| Event | Properties |
|---|---|
| `home_viewed` | `signed_in` (bool) |
| `search_started` | — |
| `shop_viewed` | `shop_id`, `category` |
| `location_permission` | `result` (granted / denied / denied_forever / off) |
| `registration_started` | `kind` (customer / business) |
| `otp_result` | `ok` (bool), `reason` (invalid / expired / network) |
| `qr_opened` | — |
| `voucher_opened` | `voucher_id` |
| `redemption_attempted` / `redemption_confirmed` | `kind` (points / voucher / stamp / cashback) |
| `sale_submitted` / `sale_result` | `result` (ok / failed / unknown), `items` (count) |

Implement as a small `Analytics` interface in `core/` with a no-op default so screens can be instrumented now and
a provider (Firebase or PostHog) chosen later.

## 6. Platform builds verified in this pass

See the delivery report in the pull request / commit message for exact commands and results.
