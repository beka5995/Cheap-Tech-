# CheapTech

CheapTech helps a buyer compare electronics, find an offer within a budget and understand why one option ranks above another. The app runs on Android and adapts to different screen sizes.

## Run

Use Flutter 3.47.2 and Dart 3.13.2. From the project folder, start the catalog server and leave its terminal open:

```powershell
py -m http.server 8080 --bind 127.0.0.1 --directory catalog_api
```

If your Python command is `python` or `python3`, use it in place of `py`. Open the folder in Android Studio, start an Android emulator from **Tools → Device Manager**, select it and press **Run**. To run from a second terminal:

```powershell
flutter pub get
flutter devices
flutter run -d emulator-5554
```

Use the ID shown by `flutter devices`. The app requests `http://10.0.2.2:8080/products.json` through the emulator. The catalog is served from the development computer and can be updated independently of the app. A hosted catalog with the same JSON format can be selected with `--dart-define=CHEAPTECH_CATALOG_URL=https://your-host/products.json`.

To check the network flow, open a device, then switch off Wi-Fi and mobile data in the **emulator** or turn on airplane mode. **Connection lost** covers the current screen. Restore the connection and wait for the catalog request to complete. To test **Catalog unavailable → Try again**, stop and restart the catalog server while the emulator stays connected to the internet.

### Physical Android device over Wi-Fi (without ADB after installation)

Connect the phone and the computer to the same Wi-Fi. Find the computer's Wi-Fi IPv4 address using `ipconfig`. From the project directory, start the catalog server in PowerShell and keep the terminal open:

```powershell
$ip = Read-Host "Computer Wi-Fi IPv4 address"
py -m http.server 8080 --bind $ip --directory catalog_api
```

In another terminal, build the demo APK with that same IP address:

```powershell
$ip = Read-Host "Computer Wi-Fi IPv4 address"
flutter build apk --debug "--dart-define=CHEAPTECH_CATALOG_URL=http://${ip}:8080/products.json"
```

Install `build/app/outputs/flutter-apk/app-debug.apk` once, then launch CheapTech from the phone. The app fetches the catalog directly from the computer over Wi-Fi. Debug builds allow HTTP for development catalog hosts. If the computer's IP changes, rebuild the APK with the new address. To test network loss, turn off both Wi-Fi and mobile data on the phone, then reconnect to Wi-Fi. After Android detects that internet access has returned, the app fetches the catalog again. You can check the catalog server by opening the configured URL in the phone's browser.

### USB / ADB reverse

For a defense that includes airplane mode, connect the phone by USB and allow USB debugging. Keep the catalog server running as described above. With one USB phone connected, run these commands from the project directory:

```powershell
adb -d reverse tcp:8080 tcp:8080
flutter devices
flutter run -d PHONE_ID --dart-define=CHEAPTECH_CATALOG_URL=http://127.0.0.1:8080/products.json
```

Replace `PHONE_ID` with the actual ID from `flutter devices`. For wireless debugging, use `adb -s PHONE_ID reverse tcp:8080 tcp:8080`. If Wi-Fi is turned off, the wireless ADB connection can drop. After restoring Wi-Fi, check that the phone is connected and repeat the reverse command before tapping **Try again**. When the app reports **Catalog unavailable**, you can check the tunnel by opening `http://127.0.0.1:8080/products.json` in the phone's browser.

## Main workflow

1. Open Discover. Filter to one of six categories. Switch between Grid and List, search by model or brand, set a price limit, or choose **Lowest first** or **Highest first**.
2. Tap a phone finish such as iPhone 16 Ultramarine, White or Teal. Open the detail screen and confirm the corresponding photo. MacBook Air uses separate Silver and Midnight photos.
3. In **Find best value**, choose Almaty, Astana or Shymkent. The budget is optional. Each model shows the cheapest eligible local offer when available, or the cheapest offer that delivers to that city. **Price only** ranks by estimated total. A specification such as **Weight** or **Battery runtime** sets the main order when selected.
4. Open **Compare** to view up to three models from one category, see technical differences and choose a priority to put the relevant leader first. Battery capacity (mAh) and runtime (hours) are separate priorities.
5. Under **Where to buy**, check the price, delivery cost, arrival estimate, warranty and optional coupon. Prices are approximate. Current retailer listings, checkout and payment processing are outside the project scope.
6. Tap **Pickup location** to see a reference pickup coordinate, calculate an approximate road route from your device, or open a pin or directions in Google Maps. The supplied sellers and pickup points are illustrative and do not identify retailer premises. Coordinates are sent to the router after selecting the location action.
7. Tap **Favorite** on a device in either catalog layout and find it under **Saved → Favorites**. Save a delivered-price target and remove it with a swipe. Undo restores the same target.
8. Open the notes icon to save a model reminder. Guest notes stay on the device. Signed-in notes belong to the local account. Open **Report damage** from a product, attach photos from the gallery and share the report through your chosen support channel. CheapTech provides the report and attachments to the platform share sheet. Confirm the recipient in the chosen app.

## Runtime architecture

| Requirement | Where it appears |
| --- | --- |
| BLoC | `lib/state/planner.dart` applies compare, finish, favorites, targets, quotes and reward events in order. |
| Cubit | `lib/state/auth.dart` handles sign-in states. `lib/state/preferences.dart` handles the city, theme, layout and rate request states. |
| Pull to refresh and REST | Discover, value, product and saved views refresh the HTTP catalog and the reference USD rate. A valid cached exchange rate survives a failed rate request. The route page calls FOSSGIS OSRM for distance, timing and geometry. |
| Connection status | Android reports changes to validated internet access. `CatalogCubit` reloads after reconnect and the app-wide screen distinguishes lost internet from an unavailable catalog server. |
| Grid/List, validation and navigation | `lib/ui/discover.dart`, `product_page.dart`, `compare.dart` and `value.dart`. The detail screen has Hero transitions, a paged photo gallery and a selectable graph. |
| Persistence | Preferences and planning data use SharedPreferences. Guest notes also use SharedPreferences. SQLite stores accounts and owner-scoped notes. |
| Camera, gallery and GPS | `lib/ui/support.dart`, `product_page.dart`, `plans.dart` and `store_route.dart`. A personal price-tag photo and a damage report are separate workflows. |
| Password hashing | `lib/database/account_store.dart` stores PBKDF2-HMAC-SHA256 hashes with 600,000 iterations and a random 16-byte salt per account. Raw passwords are not stored. Sign-in is local to the app or browser and does not authenticate with a remote service. |


Run on Android with the app installed:

```powershell
adb shell am start -a android.intent.action.VIEW -d "narxoz://store/product/apple-iphone-16-128gb" kz.cheaptech.mobile
```

Product IDs come from `catalog_api/products.json`. Use `cheaptech://product/apple-iphone-16-128gb` to avoid ambiguity if SneakShop also registers the Narxoz scheme. Native comparison links use `cheaptech://compare/<id>/<id>`.

## Verification

```powershell
flutter analyze
flutter test
flutter build apk --debug
```

The desktop SQLite test uses the standard SQLite shared library. On Debian/Ubuntu this is provided with the unversioned library name by `libsqlite3-dev`. For a restart check, select White on iPhone 16, add it to Favorites, save a price target and enable dark mode. Close and reopen the app and verify all four persisted. Save a guest note, then sign in and save an account note. Open Notes again in each mode to check that the corresponding note remains.

## Sources and data

- Photos, exact finishes, product catalogue, price history and original offer fixtures come from the supplied CheapTech project. See `IMAGE_ASSETS.md` for photo provenance and localized fallbacks.
- [FOSSGIS OSRM](https://routing.openstreetmap.de/about.html) uses [OpenStreetMap](https://www.openstreetmap.org/copyright) road data. Its public service limits heavy usage. CheapTech only initiates a route when requested and limits starts to once per second.
- [Google Maps URLs](https://developers.google.com/maps/documentation/urls/get-started) open a pin or directions without an API key. The in-app drawing displays the OSRM route geometry.

## App Screenshots

| Discover | Compare | Saved |
| :---: | :---: | :---: |
| <img src="assets/homee%20%281%29.png" alt="Device catalog" width="215"> | <img src="assets/homee%20%282%29.png" alt="Headphone comparison" width="215"> | <img src="assets/homee%20%283%29.png" alt="Favorites and price targets" width="215"> |

| Settings | Device notes | Pickup location |
| :---: | :---: | :---: |
| <img src="assets/homee%20%284%29.png" alt="Profile and application settings" width="215"> | <img src="assets/homee%20%285%29.png" alt="Device notes" width="215"> | <img src="assets/homee%20%287%29.png" alt="Approximate pickup point and directions" width="215"> |
