# Virtual Bank – mobile app

The Flutter mobile app for **Virtual Bank**, a multi-currency banking project: accounts in nine currencies, send
money, convert, top up by card, PayPal or EcoCash, and withdraw. It talks to the
[Virtual Bank API](https://github.com/al-zero/virtual-bank-api); the web version is the
[Angular portal](https://github.com/al-zero/virtual-bank-web).

Flutter 3.38 / Dart 3.10, with BLoC, go_router, dio, flutter_secure_storage and shared_preferences.

## Getting started

### 1. Install

| Tool | Version | Check with |
| --- | --- | --- |
| Flutter | 3.38 or newer (stable) | `flutter --version` |
| Android Studio with an emulator, or Xcode with a simulator (Mac only) | recent | `flutter doctor` |

Run `flutter doctor` and fix anything it marks with a cross for the platform you want.

### 2. Start the API

The app needs the API running. Follow
[the API's Getting started](https://github.com/al-zero/virtual-bank-api#getting-started) first, ideally with
`DEV_TOOLS_ENABLED=true` so you can add test money.

### 3. Run the app

```bash
git clone https://github.com/al-zero/virtual-bank-app.git
cd virtual-bank-app
flutter pub get
flutter run          # pick the emulator or simulator when asked
```

Where the app looks for the API (`lib/core/config/app_config.dart`):

| Running on | API address used |
| --- | --- |
| Android emulator | `http://10.0.2.2:8080` (the emulator's name for your computer) |
| iOS simulator, desktop or web | `http://localhost:8080` |
| A real phone | Pass your computer's address on the same Wi-Fi: `flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080` |

Debug builds are allowed to call the API over plain HTTP on your own network (Android:
`android/app/src/debug/AndroidManifest.xml`; iOS: local networking in `Info.plist`). Release builds on Android
still require HTTPS.

### 4. Sign up

Register in the app. The activation link and 6-digit code are printed in the **API's** log (no real email or SMS
is sent): copy the link (or its token) and the code into the Activate screen. Then set a transaction PIN in Settings.

### Tests

```bash
flutter analyze
flutter test
```

## Structure

```
lib/core/       API client (token refresh), secure token storage, theme, validation, router, config
lib/features/   auth, home, banking (accounts, history), payments (send), convert, topup, withdraw, move,
                cards, settings, ops (operator PayPal view)
lib/shared/     formatting (per-currency decimals) and reusable widgets
test/           unit and widget tests
```

The Overview card on the home screen and the Cards tab show sample data (they are marked "Sample").

## Theme and fonts

* Colors: `core/theme/app_colors.dart` (one seed color + success/warning extension). Change the seed to re-skin.
* Fonts: `core/theme/app_typography.dart` (Inter via google_fonts). The only place fonts are named.
* Light/Dark/System: `ThemeCubit`, saved in shared_preferences under `theme_mode`, read in `main()` before the first frame. Switch it in Settings (gear icon on the home screen).

## Tokens

Access and refresh tokens live in flutter_secure_storage (Keychain / Keystore). dio adds the Bearer token, refreshes once on 401 (single-flight) and retries; a failed refresh signs the user out.
