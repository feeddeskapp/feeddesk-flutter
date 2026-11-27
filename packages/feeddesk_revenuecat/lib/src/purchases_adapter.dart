import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

enum PaywallOutcome { purchased, cancelled, offeringNotFound, failed }

abstract interface class PurchasesAdapter {
  Future<String?> appUserId();

  Future<PaywallOutcome> presentPaywall(String offeringId);

  void onAppUserIdChanged(void Function(String appUserId) listener);
}

class RevenueCatPurchasesAdapter implements PurchasesAdapter {
  const RevenueCatPurchasesAdapter();

  @override
  Future<String?> appUserId() async {
    if (!await Purchases.isConfigured) return null;
    return Purchases.appUserID;
  }

  @override
  Future<PaywallOutcome> presentPaywall(String offeringId) async {
    final offerings = await Purchases.getOfferings();
    final offering = offerings.all[offeringId];
    if (offering == null) return PaywallOutcome.offeringNotFound;
    final result = await RevenueCatUI.presentPaywall(
      offering: offering,
      displayCloseButton: true,
    );
    return switch (result) {
      PaywallResult.purchased => PaywallOutcome.purchased,
      PaywallResult.cancelled ||
      PaywallResult.restored => PaywallOutcome.cancelled,
      PaywallResult.error ||
      PaywallResult.notPresented => PaywallOutcome.failed,
    };
  }

  @override
  void onAppUserIdChanged(void Function(String appUserId) listener) {
    Purchases.addCustomerInfoUpdateListener((info) async {
      listener(await Purchases.appUserID);
    });
  }
}
