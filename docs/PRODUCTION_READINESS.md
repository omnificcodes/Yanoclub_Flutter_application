# Production readiness — launch checklist (updated 22 Oct 2026, Phase 5)

Status values: **Verified** (evidence seen in this audit), **Not verified** (code exists, no evidence),
**Blocked** (needs an external action), **N/A**.

| Area | Status | Evidence / next action |
|---|---|---|
| Android release signing | **Blocked** | Gradle reads `android/key.properties` or `YANOCLUB_*` env vars and warns + falls back to the debug key when absent (build log shows the warning). No release keystore exists yet. Owner: create the keystore per §1 below, back it up, add to CI. |
| Secrets out of Git | **Verified** | `git ls-files` contains no `.jks`, `.keystore` or `key.properties`; API base URL comes from `--dart-define`; no tokens in the bundle. |
| Backend API configuration | **Verified (web), Not verified (mobile)** | Production web build on Forge talks to `https://yanoclub.com` (Explore listed 31 shops; private route redirected to sign-in; non-public shop returned 404 → "not available" with Retry). Native builds use the same `--dart-define` but have not been run on a device. |
| OTP delivery | **Not verified (after fix)** | SMS arrived with a blank code because the MSG91 template variable name did not match; backend 47600a4 now sends the code under `otp/OTP/var1/...` aliases. Needs one real SMS on a phone after Forge deploys. WhatsApp and e-mail channels unchanged. |
| OTP rate limiting | **Verified (code)** | `/api/auth/otp/send` throttle 6/min, `verify` and `complete` 10/min, account delete 5/min; app honours `retry_after` with a countdown and the server's `resend_seconds`. |
| HTTPS | **Verified** | Forge site and `yanoclub.com` served over HTTPS; app refuses nothing else because the base URL is https. |
| CORS / allowed origins | **Blocked** | `config/cors.php` allows every origin on every path (`allowed_origins_patterns => ['#.*#']`, `paths => ['*']`). Tighten to `api/*` and the known web origins. Owner: backend. Not changed in this phase. |
| App Links / Universal Links | **Blocked** | Not configured; `yanoclub.com/v/{token}` and `/r/{code}` open the website (which works). Needs release cert fingerprint, two well-known files in the Laravel `public/`, and a voucher-by-token mobile endpoint. See §2. |
| Privacy policy, terms, support | **Verified (routes)** | Backend routes `/privacy-policy`, `/terms-and-conditions`, `/support` exist and the Profile tab links to them. Content accuracy not reviewed. |
| Account deletion | **Verified (code + tests)** | `/api/mobile/account/delete` requires an OTP, throttled 5/min; app confirms and signs out. Not exercised on a device. |
| Crash / error monitoring | **Blocked** | No Sentry/Bugsnag/Flare in `composer.json`, no crash SDK in the app. Decide on a provider before public launch; a controlled pilot can run without it with log review. |
| Funnel analytics | **Blocked** | None. Event plan in §4; no SDK added on purpose. |
| Database backups | **Not verified** | No backup package in the Laravel repo. Forge offers scheduled database backups; confirm they are enabled and a restore has been rehearsed. Owner: whoever administers Forge. |
| Production smoke test | **Partially verified** | Web: guest Home, Explore list, category filter, private-route redirect, 404 shop handling verified via the production Forge site. Not verified: OTP login end to end, rewards, merchant POS on production. |
| Android release artifact | **Verified (builds)** | `flutter build apk --release` succeeds (77.8 MB) but is debug-signed. No device install performed. |
| Web deployment | **Verified** | `build` branch served by Forge with web directory `/`; hash routing survives refresh and direct navigation; service worker needs a hard refresh after each deploy (known). |
| Rollback plan | **Not verified** | Web: redeploy the previous `build` commit from Forge. Backend: redeploy previous `main` commit; migrations added in this work are additive (nullable columns) so rolling back code does not require rolling back the schema. Android: no store release yet. |
| Post-launch monitoring | **Blocked** | Depends on the crash-monitoring decision above; meanwhile `storage/logs/laravel.log` and Forge logs. |

## 1. Android release signing — steps

1. `keytool -genkey -v -keystore ~/yanoclub-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias yanoclub`
2. Copy `android/key.properties.example` to `android/key.properties` (git-ignored) and fill the four values, or export the `YANOCLUB_*` variables in CI.
3. `flutter build appbundle --release --dart-define=API_BASE_URL=https://yanoclub.com --dart-define=WEB_BASE_URL=https://yanoclub.com --dart-define=ENV=production`
4. Keep the keystore backed up outside Git. Losing it means the app can never be updated on Play.

Application id `com.yanoclub.yanoclub_flutter`; iOS bundle `com.yanoclub.yanoclubFlutter`.

## 2. App Links / Universal Links — what is missing

- A mobile endpoint that resolves a secure voucher `token` (today only the website resolves `/v/{token}`).
- `https://yanoclub.com/.well-known/assetlinks.json` with the SHA-256 of the **release** certificate, and
  `/.well-known/apple-app-site-association` with the Apple Team ID.
- An in-app route for `/v/:token` covering expired or malformed tokens and sign-in-required.
Order: signing first, then the two files, then the endpoint, then the `autoVerify` intent filter and iOS associated domain.

## 3. Text scaling, motion, accessibility

Root clamp 0.85–1.3×, covered by `test/text_scale_test.dart`; reduced motion covered by `test/motion_test.dart`;
screen-reader labels on QR, balances and navigation. Not verified with TalkBack on a device.

## 4. Analytics event plan (no SDK yet)

| Event | Properties |
|---|---|
| `home_viewed` | `signed_in` |
| `search_started` | — |
| `shop_viewed` | `shop_id`, `category` |
| `location_permission` | `result` |
| `registration_started` | `kind` (customer / business) |
| `otp_result` | `ok`, `reason` |
| `qr_opened` | — |
| `voucher_opened`, `scratch_revealed` | `voucher_id`, `ok` |
| `redemption_attempted` / `redemption_confirmed` | `kind` |
| `sale_submitted` / `sale_result` | `result` (ok / failed / unknown), `items` |

Never log OTPs, phone numbers, tokens or QR secrets.

## 5. Known transaction limitation

If a sale request times out after the server processed it, the app shows "could not confirm" and offers Retry with the
same idempotency key (safe: the server returns the original sale). There is no sale-status endpoint to reconcile
without retrying; if that becomes necessary, add `GET /api/mobile/merchant/sales/{idempotency_key}` on the backend.

## 6. Manual tests still required before public launch (device)

1. OTP registration and login on a real phone (SMS and WhatsApp), including resend cooldown and a wrong code.
2. Location grant and deny; nearby sorting with a real GPS fix.
3. Scratch reveal on a slow network, then kill the app and reopen the card.
4. Merchant: scan a customer QR with the camera, deny camera permission once and recover.
5. Merchant: record an itemised sale with CGST/SGST on a slow network; observe the "could not confirm" state and Retry.
6. Large text (1.3×) and reduced motion on Android settings.
7. Sign out from a merchant screen while a request is in flight.
