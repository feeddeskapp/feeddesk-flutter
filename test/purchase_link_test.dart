import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/retention/purchase_link_api.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

FeedDeskClient buildClient(FakeBackend backend) => FeedDeskClient(
  const FeedDeskOptions(
    key: 'pk_test',
    apiUrl: 'http://localhost:17430',
    captureErrors: false,
  ),
  httpClient: backend.client,
  store: MemoryStore(),
  deviceContext: FakeDeviceContext(),
  accelerationSource: () => const Stream<List<double>>.empty(),
  deviceLocale: () => 'tr-TR',
  warmUpDelay: null,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('store wire values', () {
    expect(FeedDeskPurchaseStore.appStore.wireName, 'app_store');
    expect(FeedDeskPurchaseStore.playStore.wireName, 'play_store');
    expect(FeedDeskPurchaseStore.adapty.wireName, 'adapty');
    expect(
      const PurchaseLink(FeedDeskPurchaseStore.playStore, 'tok').toJson(),
      {'provider': 'play_store', 'subscriberKey': 'tok'},
    );
  });

  test('identify sends adaptyProfileId', () async {
    final backend = FakeBackend((request, _) => FakeBackend.identifyOk());
    final client = buildClient(backend);
    addTearDown(client.dispose);
    client.identify(
      'user-1',
      revenueCatAppUserId: 'rc-1',
      adaptyProfileId: 'ad-1',
    );
    await client.session.token();
    final body = backend.requests.last.json;
    expect(body['adaptyProfileId'], 'ad-1');
    expect(body['revenueCatAppUserId'], 'rc-1');
    expect(client.purchaseAccountToken, 'eu-1');
  });

  test('linkPurchase creates a session first and posts the link', () async {
    final backend = FakeBackend((request, _) {
      if (request.path == '/sdk/v1/identify') return FakeBackend.identifyOk();
      return FakeBackend.json(200, {'ok': true});
    });
    final client = buildClient(backend);
    addTearDown(client.dispose);
    expect(client.purchaseAccountToken, isNull);

    await client.linkPurchase(FeedDeskPurchaseStore.appStore, ' 2000001 ');

    expect(backend.paths, ['/sdk/v1/identify', '/sdk/v1/subscriber-links']);
    final link = backend.requests.last;
    expect(link.request.method, 'POST');
    expect(link.request.headers['X-FeedDesk-Key'], 'pk_test');
    expect(link.request.headers['Authorization'], 'Bearer tok-1');
    expect(link.json, {'provider': 'app_store', 'subscriberKey': '2000001'});
    expect(client.purchaseAccountToken, 'eu-1');
  });

  test('linkPurchase ignores empty ids and swallows failures', () async {
    final backend = FakeBackend((request, _) {
      if (request.path == '/sdk/v1/identify') return FakeBackend.identifyOk();
      return FakeBackend.json(500, {'message': 'boom'});
    });
    final client = buildClient(backend);
    addTearDown(client.dispose);

    await client.linkPurchase(FeedDeskPurchaseStore.adapty, '  ');
    expect(backend.requests, isEmpty);

    await expectLater(
      client.linkPurchase(FeedDeskPurchaseStore.playStore, 'purchase-token'),
      completes,
    );
    expect(backend.paths.last, '/sdk/v1/subscriber-links');
  });

  test('links are sent again after identify and cleared on reset', () async {
    final backend = FakeBackend((request, _) {
      if (request.path == '/sdk/v1/identify') return FakeBackend.identifyOk();
      return FakeBackend.json(200, {'ok': true});
    });
    final client = buildClient(backend);
    addTearDown(client.dispose);

    await client.linkPurchase(FeedDeskPurchaseStore.playStore, 'pt-1');
    client.identify('user-2');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final links = backend.requests
        .where((r) => r.path == '/sdk/v1/subscriber-links')
        .toList();
    expect(links.length, 2);
    expect(links.last.json['subscriberKey'], 'pt-1');

    await client.reset();
    client.identify('user-3');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      backend.requests.where((r) => r.path == '/sdk/v1/subscriber-links'),
      hasLength(2),
    );
  });
}
