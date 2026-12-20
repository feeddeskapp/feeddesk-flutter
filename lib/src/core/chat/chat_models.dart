import 'dart:typed_data';

import '../json.dart';
import 'chat_action.dart';

enum ChatSender {
  endUser('end_user'),
  team('team'),
  ai('ai'),
  system('system');

  const ChatSender(this.wireName);

  final String wireName;

  static ChatSender fromWire(Object? value) => switch (value) {
    'team' => ChatSender.team,
    'ai' => ChatSender.ai,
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

  bool get isAi => sender == ChatSender.ai;

  String? get persona => asString(payload['persona']);

  String? get systemEvent => asString(payload['event']);

  bool get isAiHandoff => isSystem && systemEvent == aiHandoffEvent;

  static const aiHandoffEvent = 'ai_handoff';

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

class ChatAiStatus {
  const ChatAiStatus({this.enabled = false, this.personaName});

  final bool enabled;
  final String? personaName;

  static ChatAiStatus? fromJson(Object? json) {
    final map = asMapOrNull(json);
    if (map == null) return null;
    return ChatAiStatus(
      enabled: asBool(map['enabled']),
      personaName: asString(map['personaName']),
    );
  }
}

class ChatStatus {
  const ChatStatus({this.enabled = true, this.online = false, this.ai});

  final bool enabled;
  final bool online;
  final ChatAiStatus? ai;

  bool get aiEnabled => ai?.enabled ?? false;

  ChatStatus copyWith({bool? online}) =>
      ChatStatus(enabled: enabled, online: online ?? this.online, ai: ai);

  factory ChatStatus.fromJson(Map<String, Object?> json) => ChatStatus(
    enabled: asBool(json['enabled'], true),
    online: asBool(json['online']),
    ai: ChatAiStatus.fromJson(json['ai']),
  );
}

class MessagePage {
  const MessagePage({
    required this.items,
    this.hasMore = false,
    this.nextBefore,
    this.unread = 0,
  });

  final List<ChatMessage> items;
  final bool hasMore;
  final String? nextBefore;
  final int unread;

  factory MessagePage.fromJson(Map<String, Object?> json) => MessagePage(
    items: asMapList(json['items']).map(ChatMessage.fromJson).toList(),
    hasMore: asBool(json['hasMore']),
    nextBefore: asString(json['nextBefore']),
    unread: asInt(json['unread']),
  );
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

  const FeedDeskAttachment.pdf(this.bytes, {this.fileName = 'document.pdf'})
    : mimeType = 'application/pdf',
      kind = 'file';

  static const maxBytes = 10 * 1024 * 1024;
  static const acceptedMimeTypes = {
    'image/png',
    'image/jpeg',
    'image/webp',
    'application/pdf',
  };

  final Uint8List bytes;
  final String mimeType;
  final String fileName;
  final String kind;

  bool get isImage => mimeType.startsWith('image/');

  bool get isAccepted =>
      acceptedMimeTypes.contains(mimeType) &&
      bytes.isNotEmpty &&
      bytes.lengthInBytes <= maxBytes;
}
