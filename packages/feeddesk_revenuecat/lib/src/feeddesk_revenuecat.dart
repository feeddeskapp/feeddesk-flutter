import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:flutter/foundation.dart';

import 'purchases_adapter.dart';

abstract interface class FeedDeskOfferHost {
  void setOfferHandler(FeedDeskOfferHandler? handler);

  void setRevenueCatAppUserId(String? appUserId);
}

class FeedDeskStaticHost implements FeedDeskOfferHost {
  const FeedDeskStaticHost();

  @override
  void setOfferHandler(FeedDeskOfferHandler? handler) =>
      FeedDesk.setOfferHandler(handler);

  @override
  void setRevenueCatAppUserId(String? appUserId) =>
      FeedDesk.setRevenueCatAppUserId(appUserId);
}

class FeedDeskRevenueCat {
  const FeedDeskRevenueCat._();

  static Future<void> attach({
    PurchasesAdapter adapter = const RevenueCatPurchasesAdapter(),
    FeedDeskOfferHost host = const FeedDeskStaticHost(),
  }) async {
    host.setOfferHandler(offerHandler(adapter));
    try {
      host.setRevenueCatAppUserId(await adapter.appUserId());
      adapter.onAppUserIdChanged(host.setRevenueCatAppUserId);
    } catch (error) {
      debugPrint('FeedDeskRevenueCat: app user id unavailable: $error');
    }
  }

  static void detach({FeedDeskOfferHost host = const FeedDeskStaticHost()}) =>
      host.setOfferHandler(null);

  static FeedDeskOfferHandler offerHandler(PurchasesAdapter adapter) =>
      (offeringId) async {
        try {
          return switch (await adapter.presentPaywall(offeringId)) {
            PaywallOutcome.purchased => FeedDeskOfferResult.purchased,
            PaywallOutcome.cancelled => FeedDeskOfferResult.cancelled,
            PaywallOutcome.offeringNotFound ||
            PaywallOutcome.failed => FeedDeskOfferResult.unavailable,
          };
        } catch (error) {
          debugPrint('FeedDeskRevenueCat: paywall failed: $error');
          return FeedDeskOfferResult.unavailable;
        }
      };
}
