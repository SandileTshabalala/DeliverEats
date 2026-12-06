# Deliver Eats mobile apps

Two Flutter apps that use the same server as the website, plus a shared package.

| Folder | What it is |
|---|---|
| `delivereats_driver` | **Driver app.** Go online, get deliveries, navigate, mark picked up / delivered. Shares the driver's GPS **with the screen locked** (the website cannot). |
| `delivereats_customer` | **Customer app.** Browse restaurants, menus with sections and extras, basket, address with a map pin, cash / card machine / PayFast / Ozow / Peach, live order tracking on a map, ratings. |
| `delivereats_core` | Shared by both: server connection and sign-in, live updates, data models, formatting, theme. |

## Run on a phone or emulator

Start the server first (`docker compose -f docker-compose.dev.yml up` in the project folder).

```bash
cd mobile/delivereats_customer      # or delivereats_driver
flutter run
```

Which server the app talks to is set with `API_URL`:

| Where the app runs | API_URL |
|---|---|
| Android emulator, server on this computer | nothing (the default `http://10.0.2.2:8000/api/v1`) |
| Real phone on the same Wi-Fi | `flutter run --dart-define=API_URL=http://<this computer's IP>:8000/api/v1` |
| Live server | `--dart-define=API_URL=https://<your domain>/api/v1` |

Plain `http` only works in debug builds (for the computer's test server). Release builds need `https`.

The Terms and Privacy links open the website. In production that is the same address as the server;
if the website lives elsewhere, add `--dart-define=WEBSITE_URL=https://<website address>`.

## Error reports (Sentry)

Crashes and errors are sent to Sentry when the app is built with a DSN (create a Flutter project at
https://sentry.io; the server and website have their own DSNs in `.env.prod`):

```bash
flutter build appbundle --release --dart-define=API_URL=https://<your domain>/api/v1 --dart-define=SENTRY_DSN=https://...@....ingest.sentry.io/...
```

Without it nothing is sent. Reports never include screenshots, request contents, emails or phone numbers:
only the account id, so a problem can be matched to an order.

## Build for release

```bash
flutter build appbundle --release --dart-define=API_URL=https://<your domain>/api/v1   # Google Play
flutter build ipa --release --dart-define=API_URL=https://<your domain>/api/v1         # App Store (needs a Mac)
```

Before publishing:

- **Signing:** create an upload key and set it in `android/app/build.gradle.kts` (release builds are signed with the debug key until then).
- **App icons and start-up screen** come from pictures in `delivereats_core/assets/`, all cut from the full-size
  original logo (`client/public/Deliver Eats Speedy Food Logo.png`) so they stay sharp:
  `logo-mark.png` (icons, 1024 px), `icon-android-foreground.png` (Android's round/squircle icons: the symbol sits
  inside the middle circle Android shows), `splash.png` and `splash-android12.png` (start-up screen; Android 12+
  cuts it to a circle, so the symbol stays inside it). After changing them, run in each app:
  `dart run flutter_launcher_icons && dart run flutter_native_splash:create`.
- **Driver app: new-job alerts** ring with the phone locked. On Android 13+ the driver is asked once to allow
  notifications; the "New deliveries" sound can be changed in the phone's notification settings.
- **Driver app on Google Play:** location in the background needs Google's approval. In the Play Console declare "Location in the background: drivers share their position with customers while delivering", and record a short video showing the "You are online" notification. The app only shares location while the driver is online or has a delivery open, and the notification is always shown.
- **Maps:** the map pictures come from OpenStreetMap's free tile server, which is fine to start. With many customers, switch to a paid tile provider (one line in `address_screen.dart` and `orders_screen.dart`).
- **Payments:** the payment pages open inside the app and close when the payment company sends the customer back to `FRONTEND_URL/customer/payment`. That address must stay as it is on the server.

## Tests

```bash
cd mobile/delivereats_core && flutter test
cd mobile/delivereats_customer && flutter test
cd mobile/delivereats_driver && flutter test
```
