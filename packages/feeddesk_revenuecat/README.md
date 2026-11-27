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

If you don't use this package, you can open your own paywall with `FeedDesk.init(onOfferTapped: (offeringId) async { ... })` and return a `FeedDeskOfferResult`.
