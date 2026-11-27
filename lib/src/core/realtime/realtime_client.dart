import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api_client.dart';
import '../chat/chat_models.dart';
import '../json.dart';
import '../session.dart';
import 'realtime_connection.dart';

sealed class ChatRealtimeEvent {
  const ChatRealtimeEvent(this.conversationId);

  final String conversationId;
}

class ChatMessageEvent extends ChatRealtimeEvent {
  const ChatMessageEvent(super.conversationId, this.message);

  final ChatMessage message;
}

class ChatConversationEvent extends ChatRealtimeEvent {
  const ChatConversationEvent(super.conversationId, {this.status, this.unread});

  final String? status;
  final int? unread;
}

class ChatTypingEvent extends ChatRealtimeEvent {
  const ChatTypingEvent(super.conversationId, {this.name});

  final String? name;
}

class ChatPresenceEvent extends ChatRealtimeEvent {
  const ChatPresenceEvent({required this.teamOnline}) : super('');

  final bool teamOnline;
}

class ChatReadEvent extends ChatRealtimeEvent {
  const ChatReadEvent(super.conversationId, this.readAt);

  final DateTime readAt;
}

class RealtimeClient {
  RealtimeClient({
    required this.session,
    required this.publishableKey,
    required this.uri,
    RealtimeConnectionFactory? connectionFactory,
    DateTime Function()? clock,
  }) : _factory = connectionFactory ?? SocketIoConnection.new,
       _clock = clock ?? DateTime.now;

  static ChatRealtimeEvent? parse(RealtimeEvent event) {
    final data = event.data;
    switch (event.name) {
      case 'ready':
        final online = data['teamOnline'];
        return online is bool ? ChatPresenceEvent(teamOnline: online) : null;
      case 'message':
        final message = asMapOrNull(data['message']);
        if (message == null) return null;
        final parsed = ChatMessage.fromJson(message);
        final conversationId =
            asString(data['conversationId']) ?? parsed.conversationId;
        return ChatMessageEvent(
          conversationId,
          parsed.conversationId.isEmpty
              ? parsed.copyWith(conversationId: conversationId)
              : parsed,
        );
      case 'conversation':
        final id = asString(data['id']);
        if (id == null) return null;
        return ChatConversationEvent(
          id,
          status: asString(data['status']),
          unread: asIntOrNull(data['unread']),
        );
      case 'typing':
        final id = asString(data['conversationId']);
        if (id == null) return null;
        return ChatTypingEvent(id, name: asString(data['name']));
      case 'read':
        final id = asString(data['conversationId']);
        if (id == null) return null;
        return ChatReadEvent(id, asDate(data['readAt']) ?? DateTime.now());
    }
    return null;
  }

  final SessionManager session;
  final String publishableKey;
  final Uri uri;
  final RealtimeConnectionFactory _factory;
  final DateTime Function() _clock;

  final ValueNotifier<bool> connected = ValueNotifier(false);
  final StreamController<ChatRealtimeEvent> _events =
      StreamController<ChatRealtimeEvent>.broadcast(sync: true);

  RealtimeConnection? _connection;
  StreamSubscription<RealtimeEvent>? _subscription;
  int _holders = 0;
  DateTime? _lastRenewal;
  bool _stopped = false;
  bool _disposed = false;

  Stream<ChatRealtimeEvent> get events => _events.stream;

  bool get isActive => _holders > 0;

  void acquire() {
    _holders++;
    if (_holders == 1) unawaited(_open());
  }

  void release() {
    if (_holders == 0) return;
    _holders--;
    if (_holders == 0) _close();
  }

  void emitTyping(String conversationId) =>
      _connection?.emit('typing', {'conversationId': conversationId});

  Future<void> reconnect() async {
    if (!isActive) return;
    _close();
    await _open();
  }

  Future<void> _open() async {
    _stopped = false;
    String token;
    try {
      token = await session.token();
    } catch (_) {
      return;
    }
    if (!isActive || _disposed) return;
    final connection = _connection ??= _factory(uri);
    _subscription ??= connection.events.listen(_onEvent);
    connection.connect({'key': publishableKey, 'token': token});
  }

  void _onEvent(RealtimeEvent event) {
    switch (event.name) {
      case RealtimeEvent.connect:
        connected.value = true;
      case RealtimeEvent.disconnect:
        connected.value = false;
      case RealtimeEvent.connectError:
        connected.value = false;
        _onConnectError(asString(event.data['message']) ?? '');
      default:
        final parsed = parse(event);
        if (parsed != null && !_events.isClosed) _events.add(parsed);
    }
  }

  void _onConnectError(String message) {
    if (message == FeedDeskApiException.invalidKey) {
      _stopped = true;
      _connection?.disconnect();
      return;
    }
    if (message != FeedDeskApiException.sessionExpired || _stopped) return;
    final now = _clock();
    final last = _lastRenewal;
    if (last != null && now.difference(last) < const Duration(seconds: 30)) {
      return;
    }
    _lastRenewal = now;
    session.invalidateToken();
    unawaited(_open());
  }

  void _close() {
    unawaited(_subscription?.cancel());
    _subscription = null;
    _connection?.dispose();
    _connection = null;
    connected.value = false;
  }

  void dispose() {
    _disposed = true;
    _holders = 0;
    _close();
    unawaited(_events.close());
    connected.dispose();
  }
}
