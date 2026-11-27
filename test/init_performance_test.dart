import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(FeedDesk.debugReset);

  test('init sync part stays under 50 ms and makes no network call', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeBackend((request, _) => FakeBackend.identifyOk());

    final stopwatch = Stopwatch()..start();
    final future = FeedDesk.init(
      key: 'pk_test',
      apiUrl: 'http://localhost:17430',
      captureErrors: false,
      httpClient: backend.client,
    );
    stopwatch.stop();
    await future;

    expect(stopwatch.elapsedMilliseconds, lessThan(50));
    expect(FeedDesk.isInitialized, isTrue);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(backend.requests, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('feeddesk.anonymousId'), isNotEmpty);
  });

  test('identify is lazy-queued and runs in the background', () async {
    SharedPreferences.setMockInitialValues({});
    final backend = FakeBackend((request, _) => FakeBackend.identifyOk());
    await FeedDesk.init(
      key: 'pk_test',
      captureErrors: false,
      httpClient: backend.client,
      deviceContext: FakeDeviceContext(),
    );
    FeedDesk.identify('u-1', traits: {'plan': 'pro'});
    expect(backend.requests, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(backend.paths, ['/sdk/v1/identify']);
    expect(backend.requests.single.json['userId'], 'u-1');
  });
}
