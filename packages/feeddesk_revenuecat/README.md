# feeddesk_revenuecat

Optional RevenueCat plugin for the FeedDesk Flutter SDK. When a recovery offer is tapped, it opens the paywall of the corresponding RevenueCat offering, reports the `purchased` event to FeedDesk if a purchase is made, and adds the `Purchases.appUserID` value to the FeedDesk identity as `revenueCatAppUserId`. The price always comes from RevenueCat on the device, in the local currency.

```bash
flutter pub add feeddesk_flutter feeddesk_revenuecat
```

```dart
await Purchases.configure(PurchasesConfiguration('appl_...'));
await FeedDesk.init(key: 'pk_...');
await FeedDeskRevenueCat.attach();
```

Offers in direct purchase mode skip the paywall: the plugin loads the offering, picks the package with the offer's `packageId` (or the first available package) and calls `Purchases.purchase` so the App Store / Google Play sheet opens immediately. The offer button shows that package's `storeProduct.priceString`. A user cancel is reported as `cancelled`; a missing package or a store error as `unavailable`.

If you don't use this package, you can open your own paywall with `FeedDesk.init(onOfferTapped: (offeringId) async { ... })` and return a `FeedDeskOfferResult`, or pass a `FeedDeskOfferDelegate` (`init(offerDelegate:)` / `FeedDesk.setOfferDelegate`) to also handle direct offers and provide their price.
