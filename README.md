# Virtual Bank – Flutter app (phase 2)

Flutter 3.38 / Dart 3.10. BLoC, go_router, dio, flutter_secure_storage, shared_preferences.

## Set up

```bash
cd virtual_banking_app
flutter create --project-name virtual_bank_app virtual_bank_app   # skip if the folder already exists
cd virtual_bank_app
flutter pub add flutter_bloc equatable dio flutter_secure_storage shared_preferences go_router google_fonts
flutter pub add --dev bloc_test mocktail
rm -f test/widget_test.dart
# copy lib/ and test/ from this zip over the new project
flutter analyze
flutter test
```

## Platform config (one time)

**Android** – `android/app/build.gradle(.kts)`: set `minSdk = 23` (needed by flutter_secure_storage).
`android/app/src/main/AndroidManifest.xml`: add `android:usesCleartextTraffic="true"` to `<application>` (dev only, API is plain HTTP).

**iOS** – `ios/Runner/Info.plist`:
```xml
<key>NSAppTransportSecurity</key>
<dict><key>NSAllowsLocalNetworking</key><true/></dict>
```

## Run

Start the API first (`mvn spring-boot:run`), then:

```bash
flutter run                                              # simulator / emulator
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080   # physical device: your Mac's LAN IP
```
Android emulator reaches the Mac at `10.0.2.2:8080`, iOS simulator at `localhost:8080` (defaults, see `core/config/app_config.dart`).

Activation messages are printed in the API console (ConsoleNotificationSender). Copy the email link/token and the 6-digit SMS code into the app.

## Structure

```
lib/core/    api (dio client, refresh), storage (secure tokens), theme (colors, fonts, light/dark, saved mode),
             validation, router, config
lib/features/auth/   data (repository, models), bloc (login, register, activation, forgot, reset, auth), presentation
lib/features/home/   placeholder dashboard (profile + account)
lib/shared/widgets/  reusable widgets
```

## Theme and fonts

* Colors: `core/theme/app_colors.dart` (one seed color + success/warning extension). Change the seed to re-skin.
* Fonts: `core/theme/app_typography.dart` (Inter via google_fonts). The only place fonts are named.
* Light/Dark/System: `ThemeCubit`, saved in shared_preferences under `theme_mode`, read in `main()` before the first frame. Switch it in Settings (gear icon on the home screen).

## Tokens

Access and refresh tokens live in flutter_secure_storage (Keychain / Keystore). dio adds the Bearer token, refreshes once on 401 (single-flight) and retries; a failed refresh signs the user out.
