import 'dart:typed_data';

import '../json.dart';
import 'chat_action.dart';

enum ChatSender {
  endUser('end_user'),
  team('team'),
  system('system');

  const ChatSender(this.wireName);

  final String wireName;

  static ChatSender fromWire(Object? value) => switch (value) {
    'team' => ChatSender.team,
    'system' => ChatSender.system,
    _ => ChatSender.endUser,
  };
}

class ChatAttachment {
  const ChatAttachment({
    required this.id,
    this.kind,
    this.mimeType,
    this.size,
    this.fileName,
    this.width,
    this.height,
    this.url,
  });

  final String id;
  final String? kind;
  final String? mimeType;
  final int? size;
  final String? fileName;
  final int? width;
  final int? height;
  final String? url;

  bool get isImage => mimeType?.startsWith('image/') ?? kind != 'file';

  factory ChatAttachment.fromJson(Map<String, Object?> json) => ChatAttachment(
    id: asString(json['id']) ?? '',
    kind: asString(json['kind']),
    mimeType: asString(json['mimeType']),
    size: asIntOrNull(json['size']),
    fileName: asString(json['fileName']),
    width: asIntOrNull(json['width']),
    height: asIntOrNull(json['height']),
    url: asString(json['url']),
  );
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.sender,
    required this.createdAt,
    this.kind = 'text',
    this.body,
    this.payload = const {},
    this.readAt,
    this.senderName,
    this.attachments = const [],
    this.pending = false,
    this.failed = false,
    this.localAttachments = const [],
  });

  static const localPrefix = 'local-';

  final String id;
  final String conversationId;
  final ChatSender sender;
  final String kind;
  final String? body;
  final Map<String, Object?> payload;
  final DateTime createdAt;
  final DateTime? readAt;
  final String? senderName;
  final List<ChatAttachment> attachments;
  final bool pending;
  final bool failed;
  final List<FeedDeskAttachment> localAttachments;

  bool get isLocal => id.startsWith(localPrefix);

  bool get isMine => sender == ChatSender.endUser;

  bool get isSystem => sender == ChatSender.system || kind == 'system';

  String? get systemEvent => asString(payload['event']);

  List<ChatAction> get actions => sender == ChatSender.team && kind == 'text'
      ? ChatAction.parse(payload)
      : const [];

  ChatMessage copyWith({
    DateTime? readAt,
    bool? pending,
    bool? failed,
    String? conversationId,
  }) => ChatMessage(
    id: id,
    conversationId: conversationId ?? this.conversationId,
    sender: sender,
    kind: kind,
    body: body,
    payload: payload,
    createdAt: createdAt,
    readAt: readAt ?? this.readAt,
    senderName: senderName,
    attachments: attachments,
    pending: pending ?? this.pending,
    failed: failed ?? this.failed,
    localAttachments: localAttachments,
  );

  factory ChatMessage.fromJson(Map<String, Object?> json) => ChatMessage(
    id: asString(json['id']) ?? '',
    conversationId: asString(json['conversationId']) ?? '',
    sender: ChatSender.fromWire(json['sender']),
    kind: asString(json['kind']) ?? 'text',
    body: asString(json['body']),
    payload: asMap(json['payload']),
    createdAt: asDate(json['createdAt']) ?? DateTime.now(),
    readAt: asDate(json['readAt']),
    senderName: asString(json['senderName']),
    attachments: asMapList(
      json['attachments'],
    ).map(ChatAttachment.fromJson).toList(),
  );
}

class Conversation {
  const Conversation({
    required this.id,
    this.status = 'open',
    this.subject,
    this.lastMessageAt,
    this.lastMessagePreview,
    this.unread = 0,
    this.createdAt,
  });

  final String id;
  final String status;
  final String? subject;
  final DateTime? lastMessageAt;
  final String? lastMessagePreview;
  final int unread;
  final DateTime? createdAt;

  bool get isClosed => status == 'closed';

  Conversation copyWith({
    String? status,
    int? unread,
    DateTime? lastMessageAt,
    String? lastMessagePreview,
  }) => Conversation(
    id: id,
    status: status ?? this.status,
    subject: subject,
    lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    lastMessagePreview: lastMessagePreview ?? this.lastMessagePreview,
    unread: unread ?? this.unread,
    createdAt: createdAt,
  );

  factory Conversation.fromJson(Map<String, Object?> json) => Conversation(
    id: asString(json['id']) ?? '',
    status: asString(json['status']) ?? 'open',
    subject: asString(json['subject']),
    lastMessageAt: asDate(json['lastMessageAt']),
    lastMessagePreview: asString(json['lastMessagePreview']),
    unread: asInt(json['unread']),
    createdAt: asDate(json['createdAt']),
  );
}

class ChatStatus {
  const ChatStatus({this.enabled = true, this.online = false});

  final bool enabled;
  final bool online;

  factory ChatStatus.fromJson(Map<String, Object?> json) => ChatStatus(
    enabled: asBool(json['enabled'], true),
    online: asBool(json['online']),
  );
}

class MessagePage {
  const MessagePage({
    required this.items,
    this.hasMore = false,
    this.nextBefore,
  });

  final List<ChatMessage> items;
  final bool hasMore;
  final String? nextBefore;

  factory MessagePage.fromJson(Map<String, Object?> json) => MessagePage(
    items: asMapList(json['items']).map(ChatMessage.fromJson).toList(),
    hasMore: asBool(json['hasMore']),
    nextBefore: asString(json['nextBefore']),
  );
}

class StartedConversation {
  const StartedConversation({
    required this.conversation,
    required this.message,
  });

  final Conversation conversation;
  final ChatMessage message;
}

class FeedDeskAttachment {
  const FeedDeskAttachment({
    required this.bytes,
    this.mimeType = 'image/png',
    this.fileName = 'image.png',
    this.kind = 'image',
  });

  const FeedDeskAttachment.screenshot(this.bytes)
    : mimeType = 'image/png',
      fileName = 'screenshot.png',
      kind = 'screenshot';

  final Uint8List bytes;
  final String mimeType;
  final String fileName;
  final String kind;
}
