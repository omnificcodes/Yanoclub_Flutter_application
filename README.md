# YanoClub mobile app (`yanoclub_flutter`)

One Flutter app, two experiences, one backend:

- **Customer** — browse nearby shops and offers as a guest, sign in with a phone OTP, see points per shop, stamp cards, vouchers and scratch cards, show a QR at the counter.
- **Merchant POS** — opens automatically for owners and staff: record a sale, scan or look up a customer, redeem points / cashback / vouchers / stamps, see today's sales, create stamp cards and vouchers.

The Laravel app in `../YanoClub` is the only source of truth. The mobile app never computes a reward itself; every balance, point and redemption shown comes from an API response.

## Requirements

- Flutter 3.32 / Dart 3.8 (`flutter --version`)
- Android SDK (licences accepted) for Android builds; Xcode for iOS
- A reachable YanoClub backend (production, or a local `php artisan serve`)

## Run

```bash
flutter pub get

# Against production
flutter run --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=ENV=production

# Against a local backend (Android emulator reaches the host as 10.0.2.2)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8010

# Local web preview (quickest way to click through; camera/location are limited on web)
flutter run -d web-server --web-port 5173 --dart-define=API_BASE_URL=http://127.0.0.1:8010
```

`--dart-define` values (see `lib/core/config/app_config.dart`):

| Name | Default | Purpose |
|---|---|---|
| `API_BASE_URL` | `https://yanoclub.com` | Backend origin; `/api` is appended |
| `WEB_BASE_URL` | same as API | Links to terms, privacy, support, dashboard |
| `ENV` | `development` | Shown on the profile screen; `production` for release builds |

No secrets live in the app. The only credential it holds is the signed-in user's own Sanctum token, in the platform keystore (`flutter_secure_storage`).

## Build

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=ENV=production
flutter build appbundle --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=ENV=production
flutter build ipa --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=ENV=production
```

Android release builds use the debug signing config until a keystore is added (`android/app/build.gradle.kts`). Permissions are declared in `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist` (camera for scanning, foreground location for distance sorting, no background location).

## Push notifications (new orders)

A shop's owner and staff get a notification with the new-order chime for every online order or booking, even when the
app is closed (Firebase Cloud Messaging; the server side is in `docs/MOBILE_API.md` of the backend). While the app is
open nothing changes: the in-app pulse still drives the banner, the badge and the chime.

Push is optional at build time. Without the Firebase files below the app builds and runs exactly as before, with push
off (the build prints a warning). The web build never uses push.

| What | Where it goes |
|---|---|
| `google-services.json` (Firebase console > Project settings > Android app `com.yanoclub.yanoclub_flutter`) | `android/app/google-services.json` |
| `GoogleService-Info.plist` (iOS app `com.yanoclub.yanoclubFlutter`) | `ios/Runner/GoogleService-Info.plist`, added to the Runner target in Xcode |
| APNs authentication key (`.p8`, Apple Developer > Keys) | uploaded in the Firebase console > Project settings > Cloud Messaging; not stored in this repo |
| Service-account JSON (Firebase console > Project settings > Service accounts) | the **backend** only (`FIREBASE_CREDENTIALS` on the server); never in this repo or in the app |

iOS also needs, once, in Xcode: Signing & Capabilities > **Push Notifications**. The iOS deployment target is 15.0 (the
Firebase SDK's minimum). To hear the custom chime on iOS instead of the default sound, add `assets/sounds/new_order.wav`
to the Runner target (Copy Bundle Resources).

How it works in the app:

- `core/push/push_messaging.dart`: the only file that touches Firebase. `init()` answers false when the build has no
  Firebase config, and everything else then stays off.
- `core/push/push_registrar.dart`: for a signed-in merchant only, asks for notification permission, sends the token to
  `POST /api/mobile/devices` (after sign-in, on every start, and when Firebase replaces it) and removes it on sign-out
  (`POST /api/mobile/devices/remove`, then the token is deleted on the device). Customers and guests are never asked.
- `features/push/push_providers.dart`: tapping a new-order notification opens `/merchant/orders`; a push that arrives
  while the app is open triggers an immediate pulse check.
- Android: `MainActivity.kt` creates the notification channel `new_orders` with `res/raw/new_order.wav` (a copy of
  `assets/sounds/new_order.wav`; keep the two in step). The channel id and sound name are named by the server in every
  push, so change them only together with the backend.

## Test

```bash
flutter analyze
flutter test
```

`test/` covers formatting and distance helpers, model parsing (session, shops, stamp cards, vouchers), the API client (token header, 401 handling, validation errors, rate limits, network-vs-server failures, idempotent sale retry), widgets (shop cards, stamp cards, error states), route guards (guest / customer / merchant, session restore, sign-out invalidation) and push registration (`push_registration_test.dart`: merchants only, token refresh, sign-out, notification taps; the push service is a fake).

Backend tests for the endpoints this app added: `cd ../YanoClub && php artisan test --filter MobileApiTest`.

## Structure

```
lib/
  app/            app.dart (MaterialApp.router + splash), router.dart (GoRouter, guards, two shells)
  core/
    config/       AppConfig (dart-defines)
    network/      ApiClient (Dio, auth header, error envelope), ApiException
    push/         PushMessaging (Firebase Cloud Messaging behind an interface), PushRegistrar (device token ↔ server)
    security/     TokenStorage (secure storage)
    theme/        brand tokens (colors, gradient, Plus Jakarta Sans), ThemeData, spacing
    utils/        Fmt (money, distance, dates), coercion helpers, Debouncer
    widgets/      skeletons, empty/error states, cards, pills, buttons, sheets, toasts
  shared/
    models/       AppSession, Shop/ShopDetail/Offer, Membership, CustomerStampCard, VoucherAssignment…
    repositories/ Auth, Discovery, Customer, Merchant — the only places that know API paths
  features/
    auth/         session_controller (trusted session, DI graph), auth_flow (phone → OTP → name, password login), business_register_screen (industry picker → /api/signup)
    discovery/    location_controller, providers, home / explore / offers / search screens, shop detail
    customer/     rewards dashboard, my QR, activity, stamp cards, per-shop page, edit profile
    vouchers/     voucher list, detail with scratch-to-reveal
    stamp_cards/  StampCardTile
    profile/      profile tab (guest + signed in), sign-out, account deletion
    merchant/     MerchantShell, POS home, new sale flow, scanner, customers + redemption, rewards (stamp cards / vouchers / cashback / points rules), products & services, sales, shop
                  industry.dart: IndustryTheme — per-category stamp glyph, accent, wording and quick-start stamp cards (business_category from the session)
    push/         notification taps → Orders tab, foreground pushes → pulse check
    shell/        customer bottom navigation
```

State: Riverpod 3 (`Notifier` / `AsyncNotifier` / `FutureProvider`). Every provider that holds account data registers in `privateDataProviders`; sign-out and sign-in invalidate them so a second account never sees cached data from the first.

## How the app talks to the backend

| Need | Endpoint |
|---|---|
| Guest discovery | `GET /api/public/shops`, `/public/shops/{id}`, `/public/offers`, `/public/offers/{id}`, `/public/categories`, `/public/config` |
| Phone sign-in / sign-up | `POST /api/auth/otp/send`, `/auth/otp/verify`, `/auth/otp/complete` |
| Owner/staff password sign-in | `POST /api/login` (existing) |
| Trusted session / role | `GET /api/mobile/me` |
| Customer wallet | `GET /api/mobile/customer/home`, `/activity`, `/stamp-cards`, `/qr`; `POST /mobile/customer/vouchers/{id}/reveal`; existing `/customer/vouchers`, `/customer/business_detail/{id}`, `/customer/profile`, `/customer/profileDetails-update` |
| POS | existing `/get-customers`, `/store-customers`, `/store-purchase` (idempotency key), `/customer/claimables`, `/claim-points`, `/cashback/claim`, `/voucher/claim`, `/product-service/request`, `/stamp/*`, `/get-staff`; new `/mobile/merchant/transactions`, `/mobile/merchant/reward-preview`, `/mobile/merchant/customer-by-qr` |
| Campaigns / settings | existing `/owner/stamp-cards`, `/owner/vouchers`, `/owner/business-settings`, `/owner/dashboard` |

Details, payloads and deployment notes for the new endpoints: `../YanoClub/docs/MOBILE_API.md`.

## Integrity rules baked into the client

- A sale gets one idempotency key before the first submit and reuses it on retry; a timeout shows "outcome unknown — retry is safe" instead of "failed" or "saved".
- The reward preview is labelled as an estimate; the result screen shows the points the server actually issued.
- The customer QR is a signed, expiring token (`YC1.<id>.<exp>.<sig>`); the merchant app sends it to the server, which verifies it. Arbitrary QR content is never treated as an identity.
- Role is read from `/api/mobile/me`; route guards never consult a client-side flag.
- Scratch cards reveal only through `POST /mobile/customer/vouchers/{id}/reveal`, which checks ownership, expiry and prior use.
