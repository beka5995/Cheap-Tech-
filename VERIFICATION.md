# Android verification

Flutter 3.47.2 · Dart 3.13.2

| Criterion | Evidence |
| --- | --- |
| Architecture | `lib/state/catalog.dart` owns the HTTP catalog and connection state. The Android network monitor publishes to an EventChannel. UI and existing BLoC/Cubit responsibilities remain in separate files. Static analysis reported no issues. |
| UI and navigation | The tests exercise four screen sizes, both themes, Grid/List, search, ordering, comparison, Save and Find best value. The app-wide connection screen hides the active route when offline and returns to it after the catalog reloads. |
| State management | `PlannerBloc` handles selection, favorites and targets. Cubits handle catalog, settings, account and currency. Tests verify that catalog requests interrupted by a loss of connection cannot restore the old screen while offline. |
| Networking | A real HTTP request to the supplied development catalog server returned all 24 models. The in-app test uses a Wi-Fi LAN endpoint and covers startup, old responses during disconnection, a 503 response, Retry, Pull to refresh and a changed product after reconnection. Live checks of the public currency and routing endpoints returned HTTP 200. The catalog server uses supplied educational data. |
| Local persistence | Tests cover settings and selections, recovery from malformed stored settings, salted password hashes and private account notes. The app loads catalog data by HTTP. |
| Native features and defense | The project includes an Android icon and splash, the `narxoz://store/product/id` deep link, camera/gallery, GPS and the support share flow. The test suite covers a product link and image selection. See `DEFENSE_GUIDE.md` for the demo and questions. |
| Android runtime | The updated network bridge compiled separately against Android API 24 and the Flutter embedding. The debug network policy allows a LAN catalog URL. Installation, Wi-Fi isolation or firewall behavior, and reconnection on a physical POCO require verification on that network. The full APK build stopped because the Android SDK was unavailable. Running the app in the emulator and the live defense remain manual verification steps. |

All 26 Flutter tests passed. Open the folder containing `pubspec.yaml` in Android Studio and start the catalog server as described in `README.md`.
