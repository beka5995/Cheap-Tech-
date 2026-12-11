# Android verification

Flutter 3.50.2 · Dart 3.14.2

| Criterion | Evidence |
| --- | --- |
| Architecture | `lib/state/catalog.dart` owns the HTTP catalog and connection state. The Android network monitor publishes to an EventChannel. UI and existing BLoC/Cubit responsibilities remain in separate files. Static analysis reported Flutter Material deprecation notices. |
| UI and navigation | The tests exercise four screen sizes, both themes, Grid/List, search, ordering, comparison, Save and Find best value. The app-wide connection screen hides the active route when offline and returns to it after the catalog reloads. |
| State management | `PlannerBloc` handles selection, favorites and targets. Cubits handle catalog, settings, account and currency. Tests verify that catalog requests interrupted by a loss of connection cannot restore the old screen while offline. |
| Networking | A public HTTPS request to the configured GitHub catalog returned all 24 models. The response matches the supplied catalog JSON. The in-app test uses a Wi-Fi LAN endpoint and covers startup, old responses during disconnection, a 503 response, Retry, Pull to refresh and a changed product after reconnection. The catalog server uses supplied educational data. |
| Local persistence | Tests cover settings and selections, recovery from malformed stored settings, salted password hashes and private account notes. The app loads catalog data by HTTP. |
| Native features and defense | The project includes an Android icon and splash, the `narxoz://store/product/id` deep link, camera/gallery, GPS and the support share flow. The test suite covers a product link and image selection. See `DEFENSE_GUIDE.md` for the demo and questions. |
| Android runtime | The default catalog is hosted over HTTPS. The debug network policy still permits a LAN catalog URL for development. The release APK built successfully. Its signature, ARM64 libraries, launcher activity and compiled HTTPS URL were verified. Installation and launch on a physical POCO require a device check. |

All 27 Flutter tests passed, including changing the development catalog URL from the startup error screen. See `README.md` for Android installation.
