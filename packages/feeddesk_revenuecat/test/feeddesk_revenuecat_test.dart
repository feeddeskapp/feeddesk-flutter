import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_revenuecat/feeddesk_revenuecat.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePurchases implements PurchasesAdapter {
  FakePurchases(this.outcome);

  PaywallOutcome outcome;
  String? userId = 'rc-user-1';
  Object? error;
  final List<String> presented = [];
  void Function(String)? listener;

  @override
  Future<String?> appUserId() async => userId;

  @override
  void onAppUserIdChanged(void Function(String appUserId) listener) =>
      this.listener = listener;

  @override
  Future<PaywallOutcome> presentPaywall(String offeringId) async {
    presented.add(offeringId);
    if (error != null) throw error!;
    return outcome;
  }
}

class FakeHost implements FeedDeskOfferHost {
  FeedDeskOfferHandler? handler;
  final List<String?> appUserIds = [];

  @override
  void setOfferHandler(FeedDeskOfferHandler? handler) => this.handler = handler;

  @override
  void setRevenueCatAppUserId(String? appUserId) => appUserIds.add(appUserId);
}

void main() {
  test('attach installs the paywall handler and app user id', () async {
    final purchases = FakePurchases(PaywallOutcome.purchased);
    final host = FakeHost();
    await FeedDeskRevenueCat.attach(adapter: purchases, host: host);

    expect(host.appUserIds, ['rc-user-1']);
    expect(await host.handler!('winback'), FeedDeskOfferResult.purchased);
    expect(purchases.presented, ['winback']);

    purchases.listener!('rc-user-2');
    expect(host.appUserIds, ['rc-user-1', 'rc-user-2']);

    FeedDeskRevenueCat.detach(host: host);
    expect(host.handler, isNull);
  });

  test('outcomes map to FeedDesk offer results', () async {
    final purchases = FakePurchases(PaywallOutcome.cancelled);
    final handler = FeedDeskRevenueCat.offerHandler(purchases);
    expect(await handler('a'), FeedDeskOfferResult.cancelled);
    purchases.outcome = PaywallOutcome.offeringNotFound;
    expect(await handler('missing'), FeedDeskOfferResult.unavailable);
    purchases.outcome = PaywallOutcome.failed;
    expect(await handler('a'), FeedDeskOfferResult.unavailable);
    purchases.error = StateError('not configured');
    expect(await handler('a'), FeedDeskOfferResult.unavailable);
  });
}
