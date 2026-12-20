import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:feeddesk_flutter/src/ui/screenshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fakes.dart';

final _now = DateTime.now().toUtc().toIso8601String();

http.Response respond(RecordedRequest request) {
  final path = request.path;
  final method = request.request.method;
  if (path == '/sdk/v1/identify') {
    return FakeBackend.identifyOk('tok-1', {
      'feedback': true,
      'board': true,
      'changelog': true,
      'chat': true,
    });
  }
  if (path == '/sdk/v1/board') {
    return FakeBackend.json(200, {
      'items': [
        {
          'id': 'f1',
          'number': 4,
          'title': 'Koyu tema',
          'description': 'Uygulamaya koyu tema eklensin',
          'status': 'planned',
          'voteCount': 3,
          'voted': false,
          'mine': false,
          'commentCount': 1,
          'createdAt': _now,
          'roadmapItem': null,
        },
        {
          'id': 'f2',
          'number': 5,
          'title': 'CSV dışa aktarma',
          'description': '',
          'status': 'new',
          'voteCount': 1,
          'voted': true,
          'mine': true,
          'commentCount': 0,
          'createdAt': _now,
          'roadmapItem': null,
        },
      ],
      'nextCursor': null,
      'total': 2,
    });
  }
  if (path == '/sdk/v1/board/f1/vote' && method == 'POST') {
    return FakeBackend.json(201, {'id': 'f1', 'voteCount': 4, 'voted': true});
  }
  if (path == '/sdk/v1/changelog') {
    return FakeBackend.json(200, {
      'items': [
        {
          'id': 'cl1',
          'title': 'Koyu tema geldi',
          'body':
              '## Neler var\n- **Koyu** tema\n- [Detay](https://example.com)',
          'version': '2.1.0',
          'publishedAt': _now,
          'roadmapItems': [],
        },
      ],
    });
  }
  if (path == '/sdk/v1/chat/status') {
    return FakeBackend.json(200, {'enabled': true, 'online': true});
  }
  if (path == '/sdk/v1/chat/messages') {
    return FakeBackend.json(200, {
      'items': [
        {
          'id': 'm1',
          'conversationId': 'c1',
          'sender': 'end_user',
          'kind': 'text',
          'body': 'Merhaba',
          'createdAt': _now,
          'attachments': [],
        },
      ],
      'hasMore': false,
      'nextBefore': null,
      'unread': 1,
    });
  }
  if (path == '/sdk/v1/inbox') return FakeBackend.json(200, {'items': []});
  return FakeBackend.json(200, {'ok': true});
}

Future<
  ({FeedDeskClient client, FakeBackend backend, FakeRealtimeConnection socket})
>
pumpTabs(
  WidgetTester tester, {
  String language = 'tr',
  FeedDeskMediaPicker? mediaPicker,
  http.Response Function(RecordedRequest request)? responder,
}) async {
  final backend = FakeBackend((request, _) => (responder ?? respond)(request));
  final socket = FakeRealtimeConnection();
  final client = FeedDeskClient(
    FeedDeskOptions(
      key: 'pk_test',
      captureErrors: false,
      language: language,
      mediaPicker: mediaPicker,
    ),
    httpClient: backend.client,
    store: MemoryStore(),
    deviceContext: FakeDeviceContext(),
    accelerationSource: () => const Stream<List<double>>.empty(),
    realtimeConnection: (_) => socket,
    warmUpDelay: null,
  );
  addTearDown(client.dispose);
  await tester.pumpWidget(
    FeedDeskScope(
      client: client,
      showLauncher: false,
      screenshotCapture: (_) async => const ScreenshotState.failed(),
      child: const MaterialApp(home: Scaffold(body: Text('Host'))),
    ),
  );
  return (client: client, backend: backend, socket: socket);
}

void main() {
  testWidgets('tabs follow config features and board voting is optimistic', (
    tester,
  ) async {
    final env = await pumpTabs(tester);
    env.client.show(tab: FeedDeskTab.board);
    await tester.pumpAndSettle();

    for (final tab in FeedDeskTab.values) {
      expect(
        find.byKey(ValueKey('feeddesk.tab.${tab.wireName}')),
        findsOneWidget,
      );
    }
    expect(find.text('Özellik istekleri'), findsOneWidget);
    expect(find.text('Koyu tema'), findsOneWidget);
    expect(find.text('Sizin isteğiniz'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('feeddesk.vote.f1')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('feeddesk.vote.f1')),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(
      env.backend.requests.where(
        (r) => r.path == '/sdk/v1/board/f1/vote' && r.request.method == 'POST',
      ),
      hasLength(1),
    );

    await tester.tap(find.byKey(const ValueKey('feeddesk.vote.f2')));
    await tester.pumpAndSettle();
    expect(
      env.backend.requests.where((r) => r.path.contains('/board/f2/vote')),
      isEmpty,
    );
  });

  testWidgets('chat thread receives a realtime team reply', (tester) async {
    final env = await pumpTabs(tester);
    env.client.openChat();
    await tester.pumpAndSettle();
    expect(
      find.text('Ekip çevrim içi, genellikle birkaç dakikada yanıt verir.'),
      findsOneWidget,
    );
    expect(find.text('Merhaba'), findsWidgets);
    expect(env.socket.connects.single['key'], 'pk_test');

    env.socket.server('typing', {'conversationId': 'c1', 'name': 'Ayşe'});
    await tester.pump();
    expect(find.text('Ayşe yazıyor…'), findsOneWidget);

    env.socket.server('message', {
      'conversationId': 'c1',
      'message': {
        'id': 'm2',
        'conversationId': 'c1',
        'sender': 'team',
        'kind': 'text',
        'body': 'Size nasıl yardımcı olabilirim?',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'senderName': 'Ayşe',
        'attachments': [],
      },
    });
    await tester.pumpAndSettle();
    expect(find.text('Size nasıl yardımcı olabilirim?'), findsOneWidget);
    expect(find.text('Ayşe yazıyor…'), findsNothing);
    expect(
      env.backend.paths.where((p) => p == '/sdk/v1/chat/read'),
      isNotEmpty,
    );

    expect(find.byKey(const ValueKey('feeddesk.chat.input')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('feeddesk.chat.divider.m3')),
      findsNothing,
    );
    env.socket.server('message', {
      'conversationId': 'c2',
      'message': {
        'id': 'm3',
        'conversationId': 'c2',
        'sender': 'team',
        'kind': 'text',
        'body': 'Yeni konu',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'senderName': 'Ayşe',
        'attachments': [],
      },
    });
    await tester.pumpAndSettle();
    expect(find.text('Yeni konu'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('feeddesk.chat.divider.m3')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('feeddesk.chat.divider.m2')),
      findsNothing,
    );

    env.client.hide();
    await tester.pumpAndSettle();
    expect(env.socket.disposed, isTrue);
  });

  testWidgets('ai replies show a badge, typing and a talk to a person button', (
    tester,
  ) async {
    final env = await pumpTabs(
      tester,
      responder: (request) {
        switch (request.path) {
          case '/sdk/v1/chat/status':
            return FakeBackend.json(200, {
              'enabled': true,
              'online': false,
              'ai': {'enabled': true, 'personaName': 'Asistan'},
            });
          case '/sdk/v1/chat/handoff':
            return FakeBackend.json(200, {'ok': true, 'handedOff': true});
        }
        return respond(request);
      },
    );
    env.client.openChat();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('feeddesk.chat.aiNotice')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('feeddesk.chat.talkToHuman')),
      findsNothing,
    );

    env.socket.server('typing', {'conversationId': 'c1', 'from': 'ai'});
    await tester.pump();
    expect(find.text('Asistan yazıyor…'), findsOneWidget);

    env.socket.server('message', {
      'conversationId': 'c1',
      'message': {
        'id': 'a1',
        'conversationId': 'c1',
        'sender': 'ai',
        'kind': 'text',
        'body': 'Size yardımcı olabilirim.',
        'payload': {'persona': 'Asistan'},
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'attachments': [],
      },
    });
    await tester.pumpAndSettle();
    expect(find.text('Size yardımcı olabilirim.'), findsOneWidget);
    expect(find.byKey(const ValueKey('feeddesk.chat.aiBadge')), findsOneWidget);
    expect(find.text('Asistan'), findsOneWidget);
    expect(find.text('AI'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('feeddesk.chat.talkToHuman')));
    await tester.pumpAndSettle();
    final handoff = env.backend.requests.where(
      (r) => r.path == '/sdk/v1/chat/handoff',
    );
    expect(handoff, hasLength(1));
    expect(handoff.single.request.method, 'POST');
    expect(handoff.single.request.headers['Authorization'], 'Bearer tok-1');
    expect(
      find.byKey(const ValueKey('feeddesk.chat.talkToHuman')),
      findsNothing,
    );

    env.socket.server('message', {
      'conversationId': 'c1',
      'message': {
        'id': 's1',
        'conversationId': 'c1',
        'sender': 'system',
        'kind': 'system',
        'payload': {'event': 'ai_handoff'},
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'attachments': [],
      },
    });
    env.socket.server('message', {
      'conversationId': 'c1',
      'message': {
        'id': 's2',
        'conversationId': 'c1',
        'sender': 'system',
        'kind': 'system',
        'payload': {'event': 'unknown_future_event'},
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'attachments': [],
      },
    });
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Sizi ekibe aktardık. En kısa sürede bir ekip üyesi yanıt verecek.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hebrew renders tabs right-to-left with fallback strings', (
    tester,
  ) async {
    final env = await pumpTabs(tester, language: 'he');
    env.client.show(tab: FeedDeskTab.changelog);
    await tester.pumpAndSettle();

    final he = FeedDeskStrings('he');
    final title = find.text(he.t('changelog.title'));
    expect(title, findsWidgets);
    expect(Directionality.of(tester.element(title.first)), TextDirection.rtl);
    expect(find.text('Koyu tema geldi'), findsOneWidget);
    expect(find.text('Neler var'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Koyu tema geldi'))),
      TextDirection.rtl,
    );
    expect(
      Directionality.of(tester.element(find.text('Host'))),
      TextDirection.ltr,
    );
  });

  test('missing keys fall back through en, then tr', () {
    const catalog = {
      'tr': {
        'board.title': 'TR board',
        'chat.title': 'TR chat',
        'home.title': 'TR',
      },
      'en': {'chat.title': 'EN chat', 'home.title': 'EN'},
      'he': {'home.title': 'HE'},
    };
    final strings = FeedDeskStrings('he-IL', catalog: catalog);
    expect(strings.isRtl, isTrue);
    expect(strings.t('home.title'), 'HE');
    expect(strings.t('chat.title'), 'EN chat');
    expect(strings.t('board.title'), 'TR board');
    expect(strings.t('unknown.key'), 'unknown.key');

    final generated = FeedDeskStrings('he');
    expect(generated.t('marketing.title'), isNot('marketing.title'));
    expect(generated.t('tab.chat'), isNotEmpty);
    expect(
      FeedDeskStrings('pt-BR').t('roadmap.in_progress'),
      isNot('roadmap.in_progress'),
    );
  });
}
