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
    DateTime Function()? clock,
    this.typingTimeout = const Duration(seconds: 5),
    this.typingThrottle = const Duration(seconds: 3),
  }) : _clock = clock ?? DateTime.now {
    _subscription = realtime.events.listen(_onRealtime);
  }

  final ChatApi api;
  final RealtimeClient realtime;
  final Future<Map<String, Object?>> Function()? context;
  final Duration typingTimeout;
  final Duration typingThrottle;
  final DateTime Function() _clock;

  late final StreamSubscription<ChatRealtimeEvent> _subscription;
  final Map<String, ChatThread> _threads = {};
  final ValueNotifier<int> unread = ValueNotifier(0);

  ChatStatus? _status;
  List<Conversation> _conversations = const [];
  bool _loaded = false;
  bool _loading = false;
  Object? _error;
  bool _disposed = false;
  int _localCounter = 0;

  ChatStatus? get status => _status;
  List<Conversation> get conversations => _conversations;
  bool get loaded => _loaded;
  bool get loading => _loading;
  Object? get error => _error;

  DateTime now() => _clock();

  String nextLocalId() => '${ChatMessage.localPrefix}${++_localCounter}';

  Conversation? conversation(String id) {
    for (final conversation in _conversations) {
      if (conversation.id == id) return conversation;
    }
    return null;
  }

  Future<void> refreshStatus() async {
    try {
      _status = await api.status();
      _notify();
    } catch (_) {}
  }

  Future<void> refreshConversations() async {
    _loading = true;
    _error = null;
    _notify();
    try {
      _conversations = await api.conversations();
      _loaded = true;
      _syncUnread();
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _notify();
    }
  }

  ChatThread thread(String? conversationId) {
    if (conversationId == null) return ChatThread._(this, null);
    return _threads.putIfAbsent(
      conversationId,
      () => ChatThread._(this, conversationId),
    );
  }

  void _register(ChatThread thread, Conversation conversation) {
    _threads[conversation.id] = thread;
    upsertConversation(conversation);
  }

  void upsertConversation(Conversation conversation) {
    final index = _conversations.indexWhere((c) => c.id == conversation.id);
    final next = [..._conversations];
    if (index >= 0) {
      next[index] = conversation;
    } else {
      next.insert(0, conversation);
    }
    next.sort((a, b) {
      final at = a.lastMessageAt ?? a.createdAt;
      final bt = b.lastMessageAt ?? b.createdAt;
      if (at == null || bt == null) return 0;
      return bt.compareTo(at);
    });
    _conversations = next;
    _syncUnread();
    _notify();
  }

  void _updateConversation(
    String id,
    Conversation Function(Conversation) update,
  ) {
    final current = conversation(id);
    if (current != null) upsertConversation(update(current));
  }

  void _onRealtime(ChatRealtimeEvent event) {
    final thread = _threads[event.conversationId];
    switch (event) {
      case ChatMessageEvent(:final message):
        thread?._receive(message);
        final known = conversation(event.conversationId);
        if (known == null) {
          unawaited(refreshConversations());
          return;
        }
        final visible = thread?.visible ?? false;
        _updateConversation(
          event.conversationId,
          (c) => c.copyWith(
            lastMessageAt: message.createdAt,
            lastMessagePreview: message.body ?? c.lastMessagePreview,
            status: message.isSystem ? null : 'open',
            unread: !message.isMine && !visible ? c.unread + 1 : null,
          ),
        );
      case ChatConversationEvent(:final status, unread: final count):
        if (conversation(event.conversationId) == null) {
          unawaited(refreshConversations());
          return;
        }
        final visible = thread?.visible ?? false;
        _updateConversation(
          event.conversationId,
          (c) => c.copyWith(status: status, unread: visible ? 0 : count),
        );
        thread?._notify();
      case ChatTypingEvent(:final name):
        thread?._teamTyping(name);
      case ChatReadEvent(:final readAt):
        thread?._read(readAt);
      case ChatPresenceEvent(:final teamOnline):
        _status = ChatStatus(
          enabled: _status?.enabled ?? true,
          online: teamOnline,
        );
        _notify();
    }
  }

  void clear() {
    for (final thread in _threads.values) {
      thread._disposeTimers();
    }
    _threads.clear();
    _conversations = const [];
    _status = null;
    _loaded = false;
    _error = null;
    _syncUnread();
    _notify();
  }

  void _syncUnread() {
    unread.value = _conversations.fold(0, (sum, c) => sum + c.unread);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    for (final thread in _threads.values) {
      thread._disposeTimers();
    }
    unread.dispose();
    super.dispose();
  }
}

class ChatThread extends ChangeNotifier {
  ChatThread._(this.store, this._conversationId);

  final ChatStore store;
  String? _conversationId;
  List<ChatMessage> _messages = const [];
  bool _hasMore = false;
  String? _before;
  bool _loading = false;
  bool _loadingOlder = false;
  bool _loaded = false;
  Object? _error;
  String? _typingName;
  bool _typing = false;
  Timer? _typingTimer;
  DateTime? _lastTypingSent;
  bool visible = false;

  String? get conversationId => _conversationId;
  List<ChatMessage> get messages => _messages;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get loadingOlder => _loadingOlder;
  bool get loaded => _loaded;
  Object? get error => _error;
  bool get teamTyping => _typing;
  String? get typingName => _typingName;
  bool get isNew => _conversationId == null;

  Conversation? get conversation {
    final id = _conversationId;
    return id == null ? null : store.conversation(id);
  }

  ChatMessage? get lastRead => MessageTimeline.lastReadMine(_messages);

  Future<void> load() async {
    final id = _conversationId;
    if (id == null || _loading) return;
    _loading = true;
    _error = null;
    _notify();
    try {
      final page = await store.api.messages(id);
      _messages = MessageTimeline.merge(_messages, page.items);
      _hasMore = page.hasMore;
      _before =
          page.nextBefore ?? (page.items.isEmpty ? null : page.items.first.id);
      _loaded = true;
    } catch (error) {
      _error = error;
    } finally {
      _loading = false;
      _notify();
    }
    if (_loaded && visible) unawaited(markRead());
  }

  Future<void> loadOlder() async {
    final id = _conversationId;
    final before = _before;
    if (id == null || before == null || !_hasMore || _loadingOlder) return;
    _loadingOlder = true;
    _notify();
    try {
      final page = await store.api.messages(id, before: before);
      _messages = MessageTimeline.merge(_messages, page.items);
      _hasMore = page.hasMore;
      _before =
          page.nextBefore ?? (page.items.isEmpty ? null : page.items.first.id);
    } catch (_) {
    } finally {
      _loadingOlder = false;
      _notify();
    }
  }

  Future<void> markRead() async {
    final id = _conversationId;
    if (id == null) return;
    final current = conversation;
    final hasUnreadTeam = _messages.any(
      (m) => !m.isMine && m.readAt == null && !m.isLocal,
    );
    if ((current?.unread ?? 0) == 0 && !hasUnreadTeam) return;
    store._updateConversation(id, (c) => c.copyWith(unread: 0));
    try {
      await store.api.markRead(id);
    } catch (_) {}
  }

  Future<bool> send(
    String text, {
    List<FeedDeskAttachment> attachments = const [],
  }) async {
    final body = text.trim();
    if (body.isEmpty && attachments.isEmpty) return false;
    if (isNew && body.isEmpty) return false;
    final local = ChatMessage(
      id: store.nextLocalId(),
      conversationId: _conversationId ?? '',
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
      final id = _conversationId;
      ChatMessage confirmed;
      if (id == null) {
        final started = await store.api.start(
          message: local.body ?? '',
          attachmentIds: ids,
          context: await store.context?.call(),
        );
        _conversationId = started.conversation.id;
        confirmed = started.message;
        store._register(
          this,
          started.conversation.copyWith(
            lastMessageAt: confirmed.createdAt,
            lastMessagePreview: confirmed.body,
          ),
        );
      } else {
        confirmed = await store.api.send(
          id,
          body: local.body,
          attachmentIds: ids,
        );
        store._updateConversation(
          id,
          (c) => c.copyWith(
            status: 'open',
            lastMessageAt: confirmed.createdAt,
            lastMessagePreview: confirmed.body ?? c.lastMessagePreview,
          ),
        );
      }
      _messages = MessageTimeline.replaceLocal(_messages, local.id, confirmed);
      _loaded = true;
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
    final id = _conversationId;
    if (id == null) return;
    final now = store.now();
    final last = _lastTypingSent;
    if (last != null && now.difference(last) < store.typingThrottle) return;
    _lastTypingSent = now;
    store.realtime.emitTyping(id);
  }

  void _receive(ChatMessage message) {
    _messages = MessageTimeline.merge(_messages, [message]);
    if (!message.isMine) {
      _typing = false;
      _typingTimer?.cancel();
    }
    _notify();
    if (visible && !message.isMine) unawaited(markRead());
  }

  void _teamTyping(String? name) {
    _typing = true;
    _typingName = name;
    _typingTimer?.cancel();
    _typingTimer = Timer(store.typingTimeout, () {
      _typing = false;
      _notify();
    });
    _notify();
  }

  void _read(DateTime readAt) {
    final next = MessageTimeline.markRead(_messages, readAt);
    if (identical(next, _messages)) return;
    _messages = next;
    _notify();
  }

  void _disposeTimers() => _typingTimer?.cancel();

  bool _disposed = false;

  void _notify() {
    if (!_disposed && !store._disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _disposeTimers();
    super.dispose();
  }
}
