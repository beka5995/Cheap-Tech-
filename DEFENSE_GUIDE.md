# CheapTech defense guide

## Short English walkthrough

CheapTech helps me decide which device to buy and where. First I open Discover and search for an iPhone. I can switch between Grid and List and tap a color. The image changes to the photo of that exact finish.

Then I open Find best value. I enter Almaty, choose a budget and select a specification. CheapTech adds the delivery cost to the item price and applies an eligible coupon. It shows a ranked list. The app prefers a local seller when one has the item and fits my budget. I can open a pickup point in Google Maps.

I add two smartphones to Compare. The app displays the same specifications in columns and highlights measurable differences. I can save a model to Favorites or set a price target. These choices survive a restart.

The application uses BLoC for user actions and Cubit for simple settings and the account screen. The catalog is loaded by HTTP when the app opens, on pull-to-refresh, and after reconnecting. Android reports a loss of internet and the app shows Connection lost on every screen. A separate request gets the USD rate. The route screen calls a public routing service for road distance and time.

The account is stored locally in SQLite. SQLite stores a salted password hash and the account’s notes. I can save a model note as a guest or after signing in. I can also attach photos of a damaged item and open my phone’s share menu to contact a seller.

## Questions

| Question | Answer |
| --- | --- |
| What is the difference from SneakShop? | CheapTech compares specs and delivered prices. Its main actions are compare, save a target and find a better offer. |
| What does BLoC manage? | Selected models, finishes, favorites, targets, quotes and reward events. |
| Why use Cubit? | Settings, login and reference-rate requests can be expressed through straightforward methods and states. |
| What does refresh do? | It sends a GET for the catalog and another for the USD/KZT rate. The last valid exchange rate is available if the rate service fails. |
| What happens after a connection loss? | Android reports offline status, the app displays Connection lost, and the catalog is fetched again after reconnection. |
| How do you calculate delivered price? | Item price plus estimated shipping minus one eligible coupon. |
| How do you rank value? | The selected specification comes first within the budget. Price breaks ties. In Price only mode, delivered price sets the order. |
| What happens if delivery cost is unknown? | The offer has no total and cannot be a best-value recommendation. |
| What happens if users compare different categories? | The BLoC rejects the combination and keeps their current selection. |
| Why do photos change with color? | The selected finish key identifies a separate original image asset. |
| What does the location feature transmit? | Only the start and destination coordinates are sent to the route provider after the user requests a route. |
| What is a deep link? | A link like narxoz://store/product/apple-iphone-16-128gb opens a single product from outside the app. |
| Where is the password? | SQLite stores a salted PBKDF2-HMAC-SHA256 hash. The submitted password is hashed again to verify login. |
| Where are notes saved? | Guest notes use SharedPreferences. Account notes use SQLite and belong to the signed-in account. |
| Where does the support report go? | The platform share sheet opens with the description and photos. The user chooses the support channel and confirms sending. |
| What is saved offline? | Catalog photos, comparison, price targets, favorites, theme and local account notes. |
