import 'dart:convert';

import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/navigation.dart';
import 'package:feeddesk_flutter/src/feeddesk_client.dart'
    show FeedDeskPresenter;
import 'package:feeddesk_flutter/src/core/push/inbox_models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

class RecordingPresenter implements FeedDeskPresenter {
  final List<FeedDeskRoute> routes = [];

  @override
  bool get isPresenting => routes.isNotEmpty;

  @override
  void dismiss() {}

  @override
  void present(FeedDeskRoute route) => routes.add(route);
}

const payload = {
  'type': 'chat',
  'id': 'conv-1',
  'messageId': 'inapp-1',
  'deepLink': 'feeddesk://chat/conv-1',
};

void main() {
  group('FeedDeskLink.fromNotification', () {
    test('APNs userInfo map', () {
      final link = FeedDeskLink.fromNotification({
        'aps': {
          'alert': {'title': 'Ekipten yanıt', 'body': 'Merhaba'},
        },
        'feeddesk': payload,
      });
      expect(
        link,
        const FeedDeskLink(
          type: FeedDeskLinkType.chat,
          id: 'conv-1',
          messageId: 'inapp-1',
        ),
      );
    });

    test('FCM data with JSON string value', () {
      final link = FeedDeskLink.fromNotification({
        'feeddesk': jsonEncode({
          'type': 'roadmap',
          'id': 'rm-9',
          'messageId': 'inapp-2',
          'deepLink': 'feeddesk://roadmap/rm-9',
        }),
        'google.message_id': '0:123',
      });
      expect(link?.type, FeedDeskLinkType.roadmap);
      expect(link?.id, 'rm-9');
      expect(link?.messageId, 'inapp-2');
    });

    test('nested data map and deep-link-only payload', () {
      final link = FeedDeskLink.fromNotification({
        'data': {
          'feeddesk': jsonEncode({'deepLink': 'feeddesk://feedback/fb-3'}),
        },
      });
      expect(link?.type, FeedDeskLinkType.feedback);
      expect(link?.id, 'fb-3');
    });

    test('foreign or malformed payloads are ignored', () {
      expect(FeedDeskLink.fromNotification({'aps': {}}), isNull);
      expect(FeedDeskLink.fromNotification({'feeddesk': '{not json'}), isNull);
      expect(
        FeedDeskLink.fromNotification({
          'feeddesk': {'type': 'unknown'},
        }),
        isNull,
      );
    });
  });

  group('FeedDeskLink.fromUri', () {
    test('parses feeddesk://<type>/<id>', () {
      final link = FeedDeskLink.fromUri(Uri.parse('feeddesk://changelog/cl-1'));
      expect(link?.type, FeedDeskLinkType.changelog);
      expect(link?.id, 'cl-1');
      expect(link?.uri.toString(), 'feeddesk://changelog/cl-1');
    });

    test('rejects other schemes', () {
      expect(FeedDeskLink.fromUri(Uri.parse('https://chat/1')), isNull);
      expect(FeedDeskLink.fromUri(Uri.parse('feeddesk://nope/1')), isNull);
    });

    test('maps links to routes', () {
      FeedDeskRoute? route(String uri) =>
          FeedDeskRoute.fromLink(FeedDeskLink.fromUri(Uri.parse(uri))!);
      expect(route('feeddesk://chat/c1')?.tab, FeedDeskTab.chat);
      expect(route('feeddesk://roadmap/r1')?.tab, FeedDeskTab.roadmap);
      expect(route('feeddesk://feedback/f1')?.tab, FeedDeskTab.feedback);
      expect(route('feeddesk://feedback/f1')?.myFeedback, isTrue);
      expect(route('feeddesk://feedback/f1')?.itemId, 'f1');
      expect(route('feeddesk://survey/s1')?.surveyId, 's1');
      expect(FeedDeskLink.fromUri(Uri.parse('feeddesk://offer/o1')), isNull);
    });
  });

  group('client', () {
    late FakeEngagementApi engagement;
    late FeedDeskClient client;
    late RecordingPresenter presenter;

    setUp(() {
      engagement = FakeEngagementApi();
      final backend = FakeBackend((request, _) => FakeBackend.identifyOk());
      client = FeedDeskClient(
        const FeedDeskOptions(key: 'pk_test', captureErrors: false),
        httpClient: backend.client,
        store: MemoryStore(),
        deviceContext: FakeDeviceContext(),
        accelerationSource: () => const Stream<List<double>>.empty(),
        engagementApi: engagement,
        warmUpDelay: null,
      );
      presenter = RecordingPresenter();
      client.attachPresenter(presenter);
    });

    tearDown(() => client.dispose());

    test(
      'handleNotification opens the chat and marks the in-app message seen',
      () async {
        expect(
          client.handleNotification({'feeddesk': jsonEncode(payload)}),
          isTrue,
        );
        expect(presenter.routes.single.tab, FeedDeskTab.chat);
        expect(presenter.routes.single.itemId, isNull);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(engagement.seen.single, ['inapp-1']);
      },
    );

    test('handleDeepLink marks matching inbox items seen', () async {
      engagement.inboxItems = [
        const InboxItem(
          id: 'inapp-7',
          kind: 'roadmap_released',
          title: 'Yayında',
          deepLink: 'feeddesk://roadmap/rm-1',
          payload: {'type': 'roadmap', 'id': 'rm-1'},
        ),
        const InboxItem(
          id: 'inapp-8',
          kind: 'chat_reply',
          payload: {'type': 'chat', 'id': 'c-1'},
        ),
      ];
      await client.refreshInbox(force: true);
      expect(client.inbox.banner.value?.id, 'inapp-7');
      expect(client.unreadCount.value, 2);

      expect(
        client.handleDeepLink(Uri.parse('feeddesk://roadmap/rm-1')),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(presenter.routes.single.tab, FeedDeskTab.roadmap);
      expect(engagement.seen.single, ['inapp-7']);
      expect(client.inbox.banner.value?.id, 'inapp-8');
      expect(client.unreadCount.value, 1);
    });

    test(
      'setPushToken applies provider defaults and removePushToken',
      () async {
        await client.setPushToken(
          'a' * 64,
          platform: FeedDeskPushPlatform.ios,
          sandbox: true,
        );
        await client.setPushToken(
          'b' * 64,
          platform: FeedDeskPushPlatform.android,
        );
        expect(engagement.registered.map((r) => r.provider), [
          FeedDeskPushProvider.apns,
          FeedDeskPushProvider.fcm,
        ]);
        expect(
          engagement.registered.first.toJson(locale: 'tr', timezone: 'UTC'),
          {
            'token': 'a' * 64,
            'platform': 'ios',
            'provider': 'apns',
            'sandbox': true,
            'locale': 'tr',
            'timezone': 'UTC',
          },
        );
        await client.removePushToken();
        expect(engagement.removed, ['b' * 64]);
      },
    );

    test(
      'setMarketingOptIn calls preferences and rolls back on failure',
      () async {
        expect(await client.setMarketingOptIn(true), isTrue);
        expect(engagement.marketing, [true]);
        expect(client.marketingOptIn.value, isTrue);

        engagement.failMarketing = true;
        expect(await client.setMarketingOptIn(false), isFalse);
        expect(client.marketingOptIn.value, isTrue);
      },
    );
  });
}
