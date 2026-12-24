import 'dart:async';

import 'package:flutter/foundation.dart';

import '../realtime/realtime_client.dart';
import 'chat_api.dart';
import 'chat_models.dart';
import 'message_timeline.dart';

class ChatStore extends ChangeNotifier {
  ChatStore({
    required this.api,
    required this.realtime,
    this.context,
    this.logs,
    DateTime Function()? clock,
    this.typingTimeout = const Duration(seconds: 5),
    this.typingThrottle = const Duration(seconds: 3),
  }) : _clock = clock ?? DateTime.now {
    thread = ChatThread._(this);
    _subscription = realtime.events.listen(_onRealtime);
  }

  final ChatApi api;
  final RealtimeClient realtime;
  final Future<Map<String, Object?>> Function()? context;
  final Map<String, Object?> Function()? logs;
  final Duration typingTimeout;
  final Duration typingThrottle;
  final DateTime Function() _clock;

  late final ChatThread thread;
  late final StreamSubscription<ChatRealtimeEvent> _subscription;
  final ValueNotifier<int> unread = ValueNotifier(0);

  ChatStatus? _status;
  bool _disposed = false;
  int _localCounter = 0;

  ChatStatus? get status => _status;
  bool get loaded => thread.loaded;

  DateTime now() => _clock();

  String nextLocalId() => '${ChatMessage.localPrefix}${++_localCounter}';

  Future<void> refreshStatus() async {
    try {
      _status = await api.status();
      _notify();
    } catch (_) {}
  }

  void _onRealtime(ChatRealtimeEvent event) {
    switch (event) {
      case ChatMessageEvent(:final message):
        thread._receive(message);
      case ChatTypingEvent(:final name, :final from):
        thread._teamTyping(name, from);
      case ChatReadEvent(:final readAt):
        thread._read(event.conversationId, readAt);
      case ChatPresenceEvent(:final teamOnline):
        _status =
            _status?.copyWith(online: teamOnline) ??
            ChatStatus(online: teamOnline);
        _notify();
    }
  }

  void clear() {
    thread._reset();
    _status = null;
    unread.value = 0;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    thread.dispose();
    unread.dispose();
    super.dispose();
  }
}

class ChatThread extends ChangeNotifier {
  ChatThread._(this.store);

  final ChatStore store;
  List<ChatMessage> _messages = const [];
  bool _hasMore = false;
  String? _before;
  bool _loading = false;
  bool _loadingOlder = false;
  bool _loaded = false;
  Object? _error;
  String? _typingName;
  ChatTypingSource _typingFrom = ChatTypingSource.team;
  bool _typing = false;
  bool _handingOff = false;
  String? _handedOffConversation;
  Timer? _typingTimer;
  DateTime? _lastTypingSent;
  bool visible = false;

  List<ChatMessage> get messages => _messages;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingOlder => _loadingOlder;
  bool get loaded => _loaded;
  Object? get error => _error;
  bool get teamTyping => _typing;
  String? get typingName => _typingName;
  bool get typingFromAi => _typingFrom == ChatTypingSource.ai;
  bool get handingOff => _handingOff;

  String? get _currentConversationId {
    for (final message in _messages.reversed) {
      if (message.conversationId.isNotEmpty) return message.conversationId;
    }
    return null;
  }

  bool get canHandoff {
    if (!(store.status?.aiEnabled ?? false)) return false;
    final id = _currentConversationId;
    if (id == null || id == _handedOffConversation) return false;
    final current = _messages.where((m) => m.conversationId == id);
    return current.any((m) => m.isAi) && !current.any((m) => m.isAiHandoff);
  }

  Future<bool> handoff() async {
    if (_handingOff) return false;
    final id = _currentConversationId;
    _handingOff = true;
    _notify();
    try {
      await store.api.handoff();
      _handedOffConversation = id;
      return true;
    } catch (_) {
      return false;
    } finally {
      _handingOff = false;
      _notify();
    }
  }

  ChatMessage? get lastRead => MessageTimeline.lastReadMine(_messages);

  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      final page = await store.api.messages();
      _messages = MessageTimeline.merge(_messages, page.items);
      _applyPage(page);
      _loaded = true;
      store.unread.value = page.unread;
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _notify();
      store._notify();
    }
    if (_loaded && visible) unawaited(markRead());
  }

  Future<void> loadOlder() async {
    final before = _before;
    if (before == null || !_hasMore || _loadingOlder) return;
    _loadingOlder = true;
    _notify();
    try {
      final page = await store.api.messages(before: before);
      _messages = MessageTimeline.merge(_messages, page.items);
      _applyPage(page);
    } catch (_) {
    } finally {
      _loadingOlder = false;
      _notify();
    }
  }

  void _applyPage(MessagePage page) {
    _hasMore = page.hasMore;
    _before =
        page.nextBefore ?? (page.items.isEmpty ? null : page.items.first.id);
  }

  Future<void> markRead() async {
    final hasUnreadTeam = _messages.any(
      (m) => !m.isMine && m.readAt == null && !m.isLocal,
    );
    if (store.unread.value == 0 && !hasUnreadTeam) return;
    store.unread.value = 0;
    try {
      await store.api.markRead();
    } catch (_) {}
  }

  Future<bool> send(
    String text, {
    List<FeedDeskAttachment> attachments = const [],
  }) async {
    final body = text.trim();
    if (body.isEmpty && attachments.isEmpty) return false;
    final local = ChatMessage(
      id: store.nextLocalId(),
      conversationId: '',
      sender: ChatSender.endUser,
      body: body.isEmpty ? null : body,
      createdAt: store.now(),
      pending: true,
      localAttachments: attachments,
    );
    _messages = MessageTimeline.merge(_messages, [local]);
    _notify();
    return _deliver(local);
  }

  Future<bool> retry(ChatMessage message) async {
    if (!message.isLocal || !message.failed) return false;
    final pending = message.copyWith(failed: false, pending: true);
    _messages = MessageTimeline.merge(_messages, [pending]);
    _notify();
    return _deliver(pending);
  }

  Future<bool> _deliver(ChatMessage local) async {
    try {
      final ids = <String>[];
      for (final attachment in local.localAttachments) {
        ids.add(await store.api.upload(attachment));
      }
      final confirmed = await store.api.send(
        body: local.body,
        attachmentIds: ids,
        context: await store.context?.call(),
        logs: store.logs?.call(),
      );
      _messages = MessageTimeline.replaceLocal(_messages, local.id, confirmed);
      _notify();
      return true;
    } catch (_) {
      _messages = MessageTimeline.merge(_messages, [
        local.copyWith(pending: false, failed: true),
      ]);
      _notify();
      return false;
    }
  }

  void userTyping() {
    final now = store.now();
    final last = _lastTypingSent;
    if (last != null && now.difference(last) < store.typingThrottle) return;
    _lastTypingSent = now;
    store.realtime.emitTyping();
  }

  void _receive(ChatMessage message) {
    _messages = MessageTimeline.merge(_messages, [message]);
    if (!message.isMine) {
      _typing = false;
      _typingTimer?.cancel();
    }
    _notify();
    if (message.isMine) return;
    if (visible) {
      unawaited(markRead());
    } else {
      store.unread.value++;
    }
  }

  void _teamTyping(String? name, ChatTypingSource from) {
    _typing = true;
    _typingName = name;
    _typingFrom = from;
    _typingTimer?.cancel();
    _typingTimer = Timer(store.typingTimeout, () {
      _typing = false;
      _notify();
    });
    _notify();
  }

  void _read(String conversationId, DateTime readAt) {
    final next = MessageTimeline.markRead(
      _messages,
      readAt,
      conversationId: conversationId.isEmpty ? null : conversationId,
    );
    if (identical(next, _messages)) return;
    _messages = next;
    _notify();
  }

  void _reset() {
    _typingTimer?.cancel();
    _messages = const [];
    _hasMore = false;
    _before = null;
    _loaded = false;
    _error = null;
    _typing = false;
    _typingName = null;
    _typingFrom = ChatTypingSource.team;
    _handingOff = false;
    _handedOffConversation = null;
    _lastTypingSent = null;
    _notify();
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed && !store._disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _typingTimer?.cancel();
    super.dispose();
  }
}
