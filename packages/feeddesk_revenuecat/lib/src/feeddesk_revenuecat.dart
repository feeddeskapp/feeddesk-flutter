import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:flutter/foundation.dart';

import 'purchases_adapter.dart';

abstract interface class FeedDeskOfferHost {
  void setOfferDelegate(FeedDeskOfferDelegate? delegate);

  void setRevenueCatAppUserId(String? appUserId);
}

class FeedDeskStaticHost implements FeedDeskOfferHost {
  const FeedDeskStaticHost();

  @override
  void setOfferDelegate(FeedDeskOfferDelegate? delegate) =>
      FeedDesk.setOfferDelegate(delegate);

  @override
  void setRevenueCatAppUserId(String? appUserId) =>
      FeedDesk.setRevenueCatAppUserId(appUserId);
}

class RevenueCatOfferDelegate extends FeedDeskOfferDelegate {
  const RevenueCatOfferDelegate(this.adapter);

  final PurchasesAdapter adapter;

  @override
  Future<FeedDeskOfferResult> open(FeedDeskOffer offer) async {
    try {
      final outcome = offer.isDirect
          ? await adapter.purchasePackage(offer.offeringId, offer.packageId)
          : await adapter.presentPaywall(offer.offeringId);
      return switch (outcome) {
        PaywallOutcome.purchased => FeedDeskOfferResult.purchased,
        PaywallOutcome.cancelled => FeedDeskOfferResult.cancelled,
        PaywallOutcome.offeringNotFound ||
        PaywallOutcome.failed => FeedDeskOfferResult.unavailable,
      };
    } catch (error) {
      debugPrint('FeedDeskRevenueCat: purchase failed: $error');
      return FeedDeskOfferResult.unavailable;
    }
  }

  @override
  Future<String?> priceFor(FeedDeskOffer offer) async {
    if (!offer.isDirect) return null;
    try {
      return await adapter.priceString(offer.offeringId, offer.packageId);
    } catch (error) {
      debugPrint('FeedDeskRevenueCat: price unavailable: $error');
      return null;
    }
  }
}

class FeedDeskRevenueCat {
  const FeedDeskRevenueCat._();

  static Future<void> attach({
    PurchasesAdapter adapter = const RevenueCatPurchasesAdapter(),
    FeedDeskOfferHost host = const FeedDeskStaticHost(),
  }) async {
    host.setOfferDelegate(offerDelegate(adapter));
    try {
      host.setRevenueCatAppUserId(await adapter.appUserId());
      adapter.onAppUserIdChanged(host.setRevenueCatAppUserId);
    } catch (error) {
      debugPrint('FeedDeskRevenueCat: app user id unavailable: $error');
    }
  }

  static void detach({FeedDeskOfferHost host = const FeedDeskStaticHost()}) =>
      host.setOfferDelegate(null);

  static FeedDeskOfferDelegate offerDelegate(PurchasesAdapter adapter) =>
      RevenueCatOfferDelegate(adapter);

  static FeedDeskOfferHandler offerHandler(PurchasesAdapter adapter) =>
      (offeringId) => RevenueCatOfferDelegate(
        adapter,
      ).open(FeedDeskOffer(offeringId: offeringId));
}
