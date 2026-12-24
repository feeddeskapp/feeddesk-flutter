import 'dart:convert';
import 'dart:typed_data';

import 'package:feeddesk_flutter/src/core/chat/chat_models.dart';
import 'package:feeddesk_flutter/src/core/api_client.dart';
import 'package:feeddesk_flutter/src/core/feedback_service.dart';
import 'package:feeddesk_flutter/src/core/key_value_store.dart';
import 'package:feeddesk_flutter/src/core/models.dart';
import 'package:feeddesk_flutter/src/feeddesk_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fakes.dart';

FeedDeskClient buildClient(FakeBackend backend, {MemoryStore? store}) =>
    FeedDeskClient(
      const FeedDeskOptions(
        key: 'pk_test',
        apiUrl: 'http://localhost:17430',
        captureErrors: false,
      ),
      httpClient: backend.client,
      store: store ?? MemoryStore(),
      deviceContext: FakeDeviceContext(),
      deviceLocale: () => 'tr-TR',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'identify then feedback sends contract headers and masked body',
    () async {
      final backend = FakeBackend((request, call) {
        switch (request.path) {
          case '/sdk/v1/identify':
            return FakeBackend.identifyOk();
          case '/sdk/v1/feedback':
            return FakeBackend.json(201, {'id': 'fb-1', 'number': 42});
        }
        return FakeBackend.json(404, {});
      });
      final client = buildClient(backend);
      client.identify('user-7', traits: {'plan': 'pro', 'email': 'a@b.com'});
      client.setScreen('PaymentScreen');
      client.log('user mail is x@y.com', FeedDeskLogLevel.warn);
      client.track('checkout', {'card': '4111 1111 1111 1111'});

      final result = await client.feedback.submit(
        const FeedbackDraft(
          type: FeedbackType.bug,
          message: 'Kart 4111 1111 1111 1111 çalışmadı, mail a@b.com',
          title: 'Ödeme',
        ),
      );

      expect(result.id, 'fb-1');
      expect(result.number, 42);
      expect(backend.paths, ['/sdk/v1/identify', '/sdk/v1/feedback']);

      final identify = backend.requests.first;
      expect(identify.request.headers['X-FeedDesk-Key'], 'pk_test');
      expect(identify.request.headers['X-FeedDesk-Features'], 'ai-sender');
      expect(identify.request.headers['Accept-Language'], 'tr-TR');
      expect(identify.request.headers.containsKey('Authorization'), isFalse);
      final identifyBody = identify.json;
      expect(identifyBody['anonymousId'], isA<String>());
      expect(identifyBody['userId'], 'user-7');
      expect(identifyBody['email'], 'a@b.com');
      expect(identifyBody['platform'], isNotNull);
      expect(identifyBody['appVersion'], '2.3.0');

      final feedback = backend.requests.last;
      expect(feedback.request.headers['Authorization'], 'Bearer tok-1');
      expect(feedback.request.headers['X-FeedDesk-Features'], 'ai-sender');
      final body = feedback.json;
      expect(body['type'], 'bug');
      expect(body['title'], 'Ödeme');
      expect(body['message'], 'Kart [redacted] çalışmadı, mail a@b.com');
      expect(body['attachmentIds'], isEmpty);
      final context = body['context'] as Map<String, Object?>;
      expect(context['device'], 'iPhone15,2');
      expect(context['deviceModel'], 'iPhone 14 Pro');
      expect(context['os'], 'iOS');
      expect(context['osVersion'], '18.1');
      expect(context['appVersion'], '2.3.0');
      expect(context['buildNumber'], '230');
      expect(context['screen'], 'PaymentScreen');
      expect(context['locale'], 'tr-TR');
      expect(context['timezone'], isA<String>());
      expect(context['sdk'], {
        'name': 'feeddesk-flutter',
        'version': SdkInfo.version,
      });
      final logs = body['logs'] as Map<String, Object?>;
      final console = logs['console'] as List;
      expect((console.single as Map)['message'], 'user mail is [redacted]');
      expect((console.single as Map)['level'], 'warn');
      final crumbs = (logs['breadcrumbs'] as List).cast<Map>();
      final checkout = crumbs.firstWhere((c) => c['message'] == 'checkout');
      expect(checkout['data'], {'card': '[redacted]'});
      expect(jsonEncode(body).contains('x@y.com'), isFalse);
      client.dispose();
    },
  );

  test('cached valid session is reused without identify', () async {
    final backend = FakeBackend((request, call) {
      if (request.path == '/sdk/v1/identify') return FakeBackend.identifyOk();
      return FakeBackend.json(201, {'id': 'fb', 'number': 1});
    });
    final store = MemoryStore();
    final first = buildClient(backend, store: store);
    await first.feedback.submit(
      const FeedbackDraft(type: FeedbackType.general, message: 'a'),
    );
    first.dispose();

    final second = buildClient(backend, store: store);
    await second.feedback.submit(
      const FeedbackDraft(type: FeedbackType.general, message: 'b'),
    );
    expect(backend.paths, [
      '/sdk/v1/identify',
      '/sdk/v1/feedback',
      '/sdk/v1/feedback',
    ]);
    expect(backend.requests[0].json['anonymousId'], isNotNull);
    second.dispose();
  });

  test('401 SDK_SESSION_EXPIRED re-identifies and retries once', () async {
    var feedbackCalls = 0;
    var identifyCalls = 0;
    final backend = FakeBackend((request, call) {
      if (request.path == '/sdk/v1/identify') {
        identifyCalls++;
        return FakeBackend.identifyOk('tok-$identifyCalls');
      }
      feedbackCalls++;
      if (feedbackCalls == 1) {
        return FakeBackend.json(401, {
          'statusCode': 401,
          'code': 'SDK_SESSION_EXPIRED',
          'message': 'expired',
        });
      }
      return FakeBackend.json(201, {'id': 'fb-2', 'number': 2});
    });
    final client = buildClient(backend);
    final result = await client.feedback.submit(
      const FeedbackDraft(type: FeedbackType.feature, message: 'Dark mode'),
    );
    expect(result.id, 'fb-2');
    expect(backend.paths, [
      '/sdk/v1/identify',
      '/sdk/v1/feedback',
      '/sdk/v1/identify',
      '/sdk/v1/feedback',
    ]);
    expect(
      backend.requests[1].request.headers['Authorization'],
      'Bearer tok-1',
    );
    expect(
      backend.requests[3].request.headers['Authorization'],
      'Bearer tok-2',
    );
    client.dispose();
  });

  test('402 PLAN_LIMIT_REACHED surfaces as unavailable', () async {
    final backend = FakeBackend((request, call) {
      if (request.path == '/sdk/v1/identify') return FakeBackend.identifyOk();
      return FakeBackend.json(402, {
        'statusCode': 402,
        'code': 'PLAN_LIMIT_REACHED',
        'message': 'limit',
      });
    });
    final client = buildClient(backend);
    await expectLater(
      client.feedback.submit(
        const FeedbackDraft(type: FeedbackType.bug, message: 'x'),
      ),
      throwsA(
        isA<FeedDeskApiException>()
            .having((e) => e.statusCode, 'status', 402)
            .having((e) => e.isUnavailable, 'unavailable', isTrue),
      ),
    );
    expect(backend.paths, ['/sdk/v1/identify', '/sdk/v1/feedback']);
    client.dispose();
  });

  test('network failure maps to FeedDeskNetworkException', () async {
    final backend = FakeBackend((request, call) {
      throw http.ClientException('Connection refused', request.request.url);
    });
    final client = buildClient(backend);
    await expectLater(
      client.feedback.submit(
        const FeedbackDraft(type: FeedbackType.bug, message: 'x'),
      ),
      throwsA(isA<FeedDeskNetworkException>()),
    );
    client.dispose();
  });

  test('screenshot is uploaded as multipart before feedback', () async {
    final backend = FakeBackend((request, call) {
      switch (request.path) {
        case '/sdk/v1/identify':
          return FakeBackend.identifyOk();
        case '/sdk/v1/attachments':
          return FakeBackend.json(201, {
            'id': 'att-1',
            'url': 'https://x',
            'width': 10,
            'height': 20,
          });
        default:
          return FakeBackend.json(201, {'id': 'fb-3', 'number': 3});
      }
    });
    final client = buildClient(backend);
    await client.feedback.submit(
      FeedbackDraft(
        type: FeedbackType.bug,
        message: 'see screenshot',
        attachment: FeedDeskAttachment.screenshot(
          Uint8List.fromList([137, 80, 78, 71]),
        ),
      ),
    );
    expect(backend.paths, [
      '/sdk/v1/identify',
      '/sdk/v1/attachments',
      '/sdk/v1/feedback',
    ]);
    final upload = backend.requests[1];
    expect(
      upload.request.headers['content-type'],
      startsWith('multipart/form-data'),
    );
    expect(upload.body, contains('name="kind"'));
    expect(upload.body, contains('screenshot'));
    expect(upload.body, contains('image/png'));
    expect(backend.requests[2].json['attachmentIds'], ['att-1']);
    client.dispose();
  });

  test('remote config from identify is applied', () async {
    final backend = FakeBackend((request, call) => FakeBackend.identifyOk());
    final client = buildClient(backend);
    expect(client.shakeEnabled, isTrue);
    await client.session.token();
    expect(client.remoteConfig?.projectName, 'Demo');
    expect(client.shakeEnabled, isFalse);
    client.enableShakeToOpen(true);
    expect(client.shakeEnabled, isTrue);
    client.dispose();
  });
}
