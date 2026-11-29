import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_revenuecat/feeddesk_revenuecat.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class FakePurchases implements PurchasesAdapter {
  FakePurchases(this.outcome);

  PaywallOutcome outcome;
  String? userId = 'rc-user-1';
  Object? error;
  String? price = '₺49,99';
  final List<String> presented = [];
  final List<(String, String?)> bought = [];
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

  @override
  Future<PaywallOutcome> purchasePackage(
    String offeringId,
    String? packageId,
  ) async {
    bought.add((offeringId, packageId));
    if (error != null) throw error!;
    return outcome;
  }

  @override
  Future<String?> priceString(String offeringId, String? packageId) async {
    if (error != null) throw error!;
    return price;
  }
}

class FakeHost implements FeedDeskOfferHost {
  FeedDeskOfferDelegate? delegate;
  final List<String?> appUserIds = [];

  @override
  void setOfferDelegate(FeedDeskOfferDelegate? delegate) =>
      this.delegate = delegate;

  @override
  void setRevenueCatAppUserId(String? appUserId) => appUserIds.add(appUserId);
}

Package _package(String id, String price) => Package(
  id,
  PackageType.custom,
  StoreProduct('product.$id', '', id, 1, price, 'TRY'),
  const PresentedOfferingContext('winback', null, null),
);

Offerings _offerings(List<Package> packages) =>
    Offerings({'winback': Offering('winback', '', const {}, packages)});

const _direct = FeedDeskOffer(
  offeringId: 'winback',
  purchaseMode: FeedDeskOfferPurchaseMode.direct,
  packageId: 'credit',
);

void main() {
  test('attach installs the offer delegate and app user id', () async {
    final purchases = FakePurchases(PaywallOutcome.purchased);
    final host = FakeHost();
    await FeedDeskRevenueCat.attach(adapter: purchases, host: host);

    expect(host.appUserIds, ['rc-user-1']);
    expect(
      await host.delegate!.open(const FeedDeskOffer(offeringId: 'winback')),
      FeedDeskOfferResult.purchased,
    );
    expect(purchases.presented, ['winback']);
    expect(purchases.bought, isEmpty);

    purchases.listener!('rc-user-2');
    expect(host.appUserIds, ['rc-user-1', 'rc-user-2']);

    FeedDeskRevenueCat.detach(host: host);
    expect(host.delegate, isNull);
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

  test('direct offers buy the package and expose its price', () async {
    final purchases = FakePurchases(PaywallOutcome.purchased);
    final delegate = FeedDeskRevenueCat.offerDelegate(purchases);
    expect(await delegate.open(_direct), FeedDeskOfferResult.purchased);
    expect(purchases.bought, [('winback', 'credit')]);
    expect(purchases.presented, isEmpty);
    expect(await delegate.priceFor(_direct), '₺49,99');
    expect(
      await delegate.priceFor(const FeedDeskOffer(offeringId: 'winback')),
      isNull,
    );
    purchases.outcome = PaywallOutcome.cancelled;
    expect(await delegate.open(_direct), FeedDeskOfferResult.cancelled);
    purchases.outcome = PaywallOutcome.offeringNotFound;
    expect(await delegate.open(_direct), FeedDeskOfferResult.unavailable);
    purchases.error = StateError('boom');
    expect(await delegate.open(_direct), FeedDeskOfferResult.unavailable);
    expect(await delegate.priceFor(_direct), isNull);
  });

  group('RevenueCatPurchasesAdapter direct purchase', () {
    final credit = _package('credit', '₺49,99');
    final monthly = _package('monthly', '₺99,99');

    RevenueCatPurchasesAdapter adapter(
      List<Package> packages, {
      Object? error,
      List<Package>? bought,
    }) => RevenueCatPurchasesAdapter(
      loadOfferings: () async => _offerings(packages),
      buyPackage: (package) async {
        bought?.add(package);
        if (error != null) throw error;
      },
    );

    test('buys the package with the given id', () async {
      final bought = <Package>[];
      final result = await adapter([
        monthly,
        credit,
      ], bought: bought).purchasePackage('winback', 'credit');
      expect(result, PaywallOutcome.purchased);
      expect(bought.single.identifier, 'credit');
    });

    test('falls back to the first package', () async {
      final bought = <Package>[];
      final purchases = adapter([monthly, credit], bought: bought);
      expect(
        await purchases.purchasePackage('winback', 'gone'),
        PaywallOutcome.purchased,
      );
      expect(
        await purchases.purchasePackage('winback', null),
        PaywallOutcome.purchased,
      );
      expect(bought.map((p) => p.identifier), ['monthly', 'monthly']);
      expect(await purchases.priceString('winback', 'gone'), '₺99,99');
    });

    test('no package or offering is unavailable', () async {
      final bought = <Package>[];
      expect(
        await adapter([], bought: bought).purchasePackage('winback', 'credit'),
        PaywallOutcome.offeringNotFound,
      );
      expect(
        await adapter([credit]).purchasePackage('other', 'credit'),
        PaywallOutcome.offeringNotFound,
      );
      expect(await adapter([]).priceString('winback', 'credit'), isNull);
      expect(bought, isEmpty);
    });

    test('user cancel and store errors', () async {
      final cancelled = PlatformException(
        code: '${PurchasesErrorCode.purchaseCancelledError.index}',
      );
      expect(
        await adapter([
          credit,
        ], error: cancelled).purchasePackage('winback', 'credit'),
        PaywallOutcome.cancelled,
      );
      final failed = PlatformException(
        code: '${PurchasesErrorCode.storeProblemError.index}',
      );
      expect(
        await adapter([
          credit,
        ], error: failed).purchasePackage('winback', 'credit'),
        PaywallOutcome.failed,
      );
    });

    test('price string comes from the store product', () async {
      expect(
        await adapter([monthly, credit]).priceString('winback', 'credit'),
        '₺49,99',
      );
    });
  });
}
