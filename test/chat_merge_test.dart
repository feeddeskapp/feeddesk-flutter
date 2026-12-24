import 'dart:async';

import 'package:feeddesk_flutter/src/core/api_client.dart';
import 'package:feeddesk_flutter/src/core/chat/chat_api.dart';
import 'package:feeddesk_flutter/src/core/chat/chat_models.dart';
import 'package:feeddesk_flutter/src/core/chat/chat_store.dart';
import 'package:feeddesk_flutter/src/core/chat/message_timeline.dart';
import 'package:feeddesk_flutter/src/core/key_value_store.dart';
import 'package:feeddesk_flutter/src/core/realtime/realtime_client.dart';
import 'package:feeddesk_flutter/src/core/realtime/realtime_connection.dart';
import 'package:feeddesk_flutter/src/core/session.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

final t0 = DateTime.utc(2026, 11, 25, 10);

Map<String, Object?> wire(
  String id, {
  String sender = 'team',
  int minute = 0,
  String? body,
  String conversationId = 'c1',
  String kind = 'text',
  Map<String, Object?>? payload,
}) => {
  'id': id,
  'conversationId': conversationId,
  'sender': sender,
  'kind': kind,
  'body': body ?? 'msg $id',
  'payload': payload,
  'createdAt': t0.add(Duration(minutes: minute)).toIso8601String(),
  'readAt': null,
  'senderName': sender == 'team' ? 'Ayşe' : null,
  'attachments': [],
};

ChatMessage msg(String id, {String sender = 'team', int minute = 0}) =>
    ChatMessage.fromJson(wire(id, sender: sender, minute: minute));

ChatMessage msgIn(String id, String conversationId, {int minute = 0}) =>
    ChatMessage.fromJson(
      wire(id, minute: minute, conversationId: conversationId),
    );

class FakeChatApi implements ChatApi {
  final List<String?> beforeCalls = [];
  final List<Map<String, Object?>?> contexts = [];
  final List<Map<String, Object?>?> logs = [];
  Completer<ChatMessage>? pendingSend;
  int reads = 0;
  int uploads = 0;
  int handoffs = 0;
  bool failHandoff = false;
  ChatStatus chatStatus = const ChatStatus(online: true);

  @override
  Future<void> markRead() async => reads++;

  @override
  Future<bool> handoff() async {
    handoffs++;
    if (failHandoff) throw const FeedDeskNetworkException('offline');
    return true;
  }

  @override
  Future<MessagePage> messages({String? before, int limit = 30}) async {
    beforeCalls.add(before);
    if (before == null) {
      return MessagePage(
        items: [
          msg('m3', minute: 3),
          msg('m4', sender: 'end_user', minute: 4),
        ],
        hasMore: true,
        nextBefore: 'm3',
        unread: 1,
      );
    }
    return MessagePage(
      items: [msgIn('m1', 'c0', minute: 1), msg('m2', minute: 2)],
    );
  }

  @override
  Future<ChatMessage> send({
    String? body,
    List<String> attachmentIds = const [],
    Map<String, Object?>? context,
    Map<String, Object?>? logs,
  }) {
    contexts.add(context);
    this.logs.add(logs);
    final completer = pendingSend = Completer<ChatMessage>();
    return completer.future;
  }

  @override
  Future<ChatStatus> status() async => chatStatus;

  @override
  Future<String> upload(FeedDeskAttachment attachment) async =>
      'att-${++uploads}';
}

({
  ChatStore store,
  FakeChatApi api,
  FakeRealtimeConnection socket,
  FakeBackend backend,
})
build() {
  final backend = FakeBackend(
    (request, call) => FakeBackend.identifyOk('tok-$call'),
  );
  final api = FeedDeskApiClient(
    apiUrl: 'http://localhost:17430',
    publishableKey: 'pk_test',
    acceptLanguage: () => 'tr',
    httpClient: backend.client,
  );
  final session = SessionManager(
    api: api,
    store: MemoryStore(),
    environment: () async => const IdentityEnvironment(
      locale: 'tr-TR',
      timezone: 'Europe/Istanbul',
      platform: 'ios',
    ),
    scope: 'test',
  );
  final socket = FakeRealtimeConnection();
  final realtime = RealtimeClient(
    session: session,
    publishableKey: 'pk_test',
    uri: api.socketUri,
    connectionFactory: (_) => socket,
  );
  final chatApi = FakeChatApi();
  final store = ChatStore(
    api: chatApi,
    realtime: realtime,
    clock: () => t0,
    context: () async => {'screen': 'home'},
  );
  return (store: store, api: chatApi, socket: socket, backend: backend);
}

Future<void> flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('timeline merge dedupes by id, keeps order and preserves readAt', () {
    final read = msg(
      'b',
      sender: 'end_user',
      minute: 2,
    ).copyWith(readAt: t0.add(const Duration(minutes: 5)));
    final merged = MessageTimeline.merge(
      [msg('c', minute: 3), read],
      [
        msg('a', minute: 1),
        msg('b', sender: 'end_user', minute: 2),
        msg('c', minute: 3),
      ],
    );
    expect(merged.map((m) => m.id), ['a', 'b', 'c']);
    expect(merged[1].readAt, isNotNull);
  });

  test(
    'REST response and socket echo of the same message appear once',
    () async {
      final env = build();
      final thread = env.store.thread;
      env.store.realtime.acquire();
      await thread.load();
      await flush();
      expect(thread.messages.map((m) => m.id), ['m3', 'm4']);
      expect(env.store.unread.value, 1);

      final sending = thread.send('Merhaba');
      await flush();
      expect(thread.messages.last.isLocal, isTrue);
      expect(thread.messages.last.pending, isTrue);
      expect(env.api.contexts.single, {'screen': 'home'});

      env.socket.server('message', {
        'conversationId': 'c1',
        'message': wire('m5', sender: 'end_user', minute: 5, body: 'Merhaba'),
      });
      expect(thread.messages.where((m) => m.id == 'm5').length, 1);

      env.api.pendingSend!.complete(
        ChatMessage.fromJson(
          wire('m5', sender: 'end_user', minute: 5, body: 'Merhaba'),
        ),
      );
      expect(await sending, isTrue);
      expect(thread.messages.map((m) => m.id), ['m3', 'm4', 'm5']);
      expect(thread.messages.any((m) => m.isLocal), isFalse);

      env.socket.server('message', {
        'conversationId': 'c1',
        'message': wire('m5', sender: 'end_user', minute: 5, body: 'Merhaba'),
      });
      expect(thread.messages.map((m) => m.id), ['m3', 'm4', 'm5']);
      env.store.dispose();
    },
  );

  test(
    'older pages prepend, team replies mark read, read receipts and typing',
    () async {
      final env = build();
      env.store.realtime.acquire();
      final thread = env.store.thread..visible = true;
      await thread.load();
      await flush();
      expect(env.api.reads, 1);
      expect(env.store.unread.value, 0);

      await thread.loadOlder();
      expect(env.api.beforeCalls, [null, 'm3']);
      expect(thread.messages.map((m) => m.id), ['m1', 'm2', 'm3', 'm4']);
      expect(thread.hasMore, isFalse);

      env.socket.server('typing', {'conversationId': 'c1', 'name': 'Ayşe'});
      expect(thread.teamTyping, isTrue);
      expect(thread.typingName, 'Ayşe');

      env.socket.server('message', {
        'conversationId': 'c1',
        'message': wire('m6', minute: 6),
      });
      await flush();
      expect(thread.teamTyping, isFalse);
      expect(thread.messages.last.id, 'm6');
      expect(env.api.reads, 2);

      expect(thread.lastRead, isNull);
      env.socket.server('read', {
        'conversationId': 'c1',
        'readAt': t0.add(const Duration(minutes: 7)).toIso8601String(),
      });
      expect(thread.lastRead?.id, 'm4');

      thread.visible = false;
      env.socket.server('message', {
        'conversationId': 'c2',
        'message': wire('m7', minute: 8, conversationId: 'c2'),
      });
      expect(env.store.unread.value, 1);
      expect(thread.messages.last.id, 'm7');
      env.store.dispose();
    },
  );

  test('divider marks where a new conversation starts', () {
    final messages = MessageTimeline.merge(const [], [
      msgIn('a', 'c1', minute: 1),
      msgIn('b', 'c1', minute: 2),
      msgIn('c', 'c2', minute: 3),
      ChatMessage(
        id: '${ChatMessage.localPrefix}1',
        conversationId: '',
        sender: ChatSender.endUser,
        createdAt: t0,
      ),
    ]);
    expect(
      [
        for (var i = 0; i < messages.length; i++)
          MessageTimeline.startsConversation(messages, i),
      ],
      [false, false, true, false],
    );
  });

  test(
    'empty messages are not sent and outgoing typing is throttled',
    () async {
      final env = build();
      env.store.realtime.acquire();
      await flush();
      final thread = env.store.thread;
      expect(await thread.send('   '), isFalse);

      thread.userTyping();
      thread.userTyping();
      expect(env.socket.emitted.length, 1);
      expect(env.socket.emitted.single.$1, 'typing');
      expect(env.socket.emitted.single.$2, isEmpty);
      env.store.dispose();
    },
  );

  test('socket parse maps system converted messages', () {
    final event = RealtimeClient.parse(
      const RealtimeEvent('message', {
        'conversationId': 'c1',
        'message': {
          'id': 's1',
          'sender': 'system',
          'kind': 'system',
          'payload': {'event': 'converted', 'type': 'bug', 'number': 12},
          'createdAt': '2026-11-25T10:00:00.000Z',
        },
      }),
    );
    expect(event, isA<ChatMessageEvent>());
    final message = (event as ChatMessageEvent).message;
    expect(message.isSystem, isTrue);
    expect(message.systemEvent, 'converted');
    expect(message.conversationId, 'c1');
  });

  test(
    'connect_error SDK_SESSION_EXPIRED re-identifies and reconnects',
    () async {
      final env = build();
      env.store.realtime.acquire();
      await flush();
      await flush();
      expect(env.socket.connects.length, 1);
      final firstToken = env.socket.connects.single['token'];
      expect(env.socket.connects.single['key'], 'pk_test');
      expect(env.socket.connects.single['features'], ['ai-sender']);

      env.socket.server('connect_error', {'message': 'SDK_SESSION_EXPIRED'});
      await flush();
      expect(env.socket.connects.length, 2);
      expect(env.socket.connects.last['token'], isNot(firstToken));
      expect(env.backend.paths.where((p) => p == '/sdk/v1/identify').length, 2);
      env.store.dispose();
    },
  );

  test('ai sender, persona and ai_handoff system message are parsed', () {
    final ai = ChatMessage.fromJson(
      wire('a1', sender: 'ai', payload: {'persona': 'Asistan'}),
    );
    expect(ai.sender, ChatSender.ai);
    expect(ai.isAi, isTrue);
    expect(ai.isMine, isFalse);
    expect(ai.persona, 'Asistan');
    expect(ai.actions, isEmpty);

    final handoff = ChatMessage.fromJson(
      wire(
        's1',
        sender: 'system',
        kind: 'system',
        payload: {'event': 'ai_handoff'},
      ),
    );
    expect(handoff.isAiHandoff, isTrue);
    expect(ai.isAiHandoff, isFalse);
  });

  test('chat status parses ai settings and tolerates older servers', () {
    final status = ChatStatus.fromJson({
      'enabled': true,
      'online': false,
      'ai': {'enabled': true, 'personaName': 'Asistan'},
    });
    expect(status.aiEnabled, isTrue);
    expect(status.ai?.personaName, 'Asistan');
    expect(status.copyWith(online: true).ai?.personaName, 'Asistan');

    final legacy = ChatStatus.fromJson({'enabled': true, 'online': true});
    expect(legacy.ai, isNull);
    expect(legacy.aiEnabled, isFalse);

    final noPersona = ChatStatus.fromJson({
      'ai': {'enabled': false, 'personaName': null},
    });
    expect(noPersona.aiEnabled, isFalse);
    expect(noPersona.ai?.personaName, isNull);
  });

  test('typing from ai is marked and older payloads default to team', () async {
    final ai = RealtimeClient.parse(
      const RealtimeEvent('typing', {
        'conversationId': 'c1',
        'name': 'Asistan',
        'from': 'ai',
      }),
    );
    expect((ai as ChatTypingEvent).from, ChatTypingSource.ai);
    expect(ai.name, 'Asistan');
    final legacy = RealtimeClient.parse(
      const RealtimeEvent('typing', {'conversationId': 'c1', 'name': 'Ayşe'}),
    );
    expect((legacy as ChatTypingEvent).from, ChatTypingSource.team);

    final env = build();
    env.store.realtime.acquire();
    await flush();
    final thread = env.store.thread;
    env.socket.server('typing', {'conversationId': 'c1', 'from': 'ai'});
    expect(thread.teamTyping, isTrue);
    expect(thread.typingFromAi, isTrue);
    expect(thread.typingName, isNull);
    env.store.dispose();
  });

  test('handoff is offered for ai conversations and hidden after it', () async {
    final env = build();
    env.api.chatStatus = const ChatStatus(
      ai: ChatAiStatus(enabled: true, personaName: 'Asistan'),
    );
    env.store.realtime.acquire();
    await flush();
    final thread = env.store.thread..visible = true;
    await thread.load();
    expect(thread.canHandoff, isFalse);

    env.socket.server('message', {
      'conversationId': 'c1',
      'message': wire('a1', sender: 'ai', minute: 5),
    });
    await flush();
    expect(env.store.unread.value, 0);
    expect(thread.canHandoff, isFalse);

    await env.store.refreshStatus();
    expect(thread.canHandoff, isTrue);

    env.api.failHandoff = true;
    expect(await thread.handoff(), isFalse);
    expect(thread.canHandoff, isTrue);

    env.api.failHandoff = false;
    expect(await thread.handoff(), isTrue);
    expect(env.api.handoffs, 2);
    expect(thread.canHandoff, isFalse);

    env.socket.server('message', {
      'conversationId': 'c2',
      'message': wire('a2', sender: 'ai', minute: 7, conversationId: 'c2'),
    });
    expect(thread.canHandoff, isTrue);

    env.socket.server('message', {
      'conversationId': 'c2',
      'message': wire(
        's2',
        sender: 'system',
        kind: 'system',
        minute: 8,
        conversationId: 'c2',
        payload: {'event': 'ai_handoff'},
      ),
    });
    expect(thread.canHandoff, isFalse);
    env.store.dispose();
  });
}
