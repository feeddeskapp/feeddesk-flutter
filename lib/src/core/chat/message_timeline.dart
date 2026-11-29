import 'chat_models.dart';

class MessageTimeline {
  const MessageTimeline._();

  static List<ChatMessage> merge(
    List<ChatMessage> existing,
    Iterable<ChatMessage> incoming,
  ) {
    final byId = <String, ChatMessage>{
      for (final message in existing) message.id: message,
    };
    for (final message in incoming) {
      if (message.id.isEmpty) continue;
      final previous = byId[message.id];
      byId[message.id] = previous == null
          ? message
          : message.copyWith(readAt: message.readAt ?? previous.readAt);
    }
    return sort(byId.values);
  }

  static List<ChatMessage> replaceLocal(
    List<ChatMessage> existing,
    String localId,
    ChatMessage confirmed,
  ) => merge(existing.where((m) => m.id != localId).toList(), [confirmed]);

  static List<ChatMessage> markRead(
    List<ChatMessage> existing,
    DateTime readAt, {
    String? conversationId,
  }) {
    var changed = false;
    final result = [
      for (final message in existing)
        if (message.isMine &&
            !message.isLocal &&
            message.readAt == null &&
            (conversationId == null ||
                message.conversationId == conversationId))
          () {
            changed = true;
            return message.copyWith(readAt: readAt);
          }()
        else
          message,
    ];
    return changed ? result : existing;
  }

  static List<ChatMessage> sort(Iterable<ChatMessage> messages) {
    final list = messages.toList();
    list.sort((a, b) {
      if (a.isLocal != b.isLocal) return a.isLocal ? 1 : -1;
      final byTime = a.createdAt.compareTo(b.createdAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return list;
  }

  static ChatMessage? lastReadMine(List<ChatMessage> messages) {
    for (var i = messages.length - 1; i >= 0; i--) {
      final message = messages[i];
      if (message.isMine && !message.isLocal) {
        return message.readAt != null ? message : null;
      }
    }
    return null;
  }

  static bool startsConversation(List<ChatMessage> messages, int index) {
    if (index <= 0 || index >= messages.length) return false;
    final previous = messages[index - 1].conversationId;
    final current = messages[index].conversationId;
    return previous.isNotEmpty && current.isNotEmpty && previous != current;
  }
}
