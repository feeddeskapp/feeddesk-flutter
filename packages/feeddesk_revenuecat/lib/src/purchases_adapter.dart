import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:purchases_ui_flutter/purchases_ui_flutter.dart';

enum PaywallOutcome { purchased, cancelled, offeringNotFound, failed }

abstract interface class PurchasesAdapter {
  Future<String?> appUserId();

  Future<PaywallOutcome> presentPaywall(String offeringId);

  Future<PaywallOutcome> purchasePackage(String offeringId, String? packageId);

  Future<String?> priceString(String offeringId, String? packageId);

  void onAppUserIdChanged(void Function(String appUserId) listener);
}

typedef OfferingsLoader = Future<Offerings> Function();

typedef PackagePurchaser = Future<void> Function(Package package);

class RevenueCatPurchasesAdapter implements PurchasesAdapter {
  const RevenueCatPurchasesAdapter({
    this.loadOfferings = Purchases.getOfferings,
    this.buyPackage = _purchase,
  });

  final OfferingsLoader loadOfferings;
  final PackagePurchaser buyPackage;

  static Future<void> _purchase(Package package) async {
    await Purchases.purchase(PurchaseParams.package(package));
  }

  static Package? selectPackage(
    Offerings offerings,
    String offeringId,
    String? packageId,
  ) {
    final packages = offerings.all[offeringId]?.availablePackages ?? const [];
    for (final package in packages) {
      if (package.identifier == packageId) return package;
    }
    return packages.isEmpty ? null : packages.first;
  }

  @override
  Future<String?> appUserId() async {
    if (!await Purchases.isConfigured) return null;
    return Purchases.appUserID;
  }

  @override
  Future<PaywallOutcome> presentPaywall(String offeringId) async {
    final offerings = await loadOfferings();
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
  Future<PaywallOutcome> purchasePackage(
    String offeringId,
    String? packageId,
  ) async {
    final package = selectPackage(await loadOfferings(), offeringId, packageId);
    if (package == null) return PaywallOutcome.offeringNotFound;
    try {
      await buyPackage(package);
      return PaywallOutcome.purchased;
    } on PlatformException catch (error) {
      return PurchasesErrorHelper.getErrorCode(error) ==
              PurchasesErrorCode.purchaseCancelledError
          ? PaywallOutcome.cancelled
          : PaywallOutcome.failed;
    }
  }

  @override
  Future<String?> priceString(String offeringId, String? packageId) async =>
      selectPackage(
        await loadOfferings(),
        offeringId,
        packageId,
      )?.storeProduct.priceString;

  @override
  void onAppUserIdChanged(void Function(String appUserId) listener) {
    Purchases.addCustomerInfoUpdateListener((info) async {
      listener(await Purchases.appUserID);
    });
  }
}
