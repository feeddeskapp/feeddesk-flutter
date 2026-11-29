import '../json.dart';
import 'feeddesk_link.dart';

class InboxItem {
  const InboxItem({
    required this.id,
    required this.kind,
    this.title,
    this.body,
    this.deepLink,
    this.payload = const {},
    this.createdAt,
  });

  static const bannerKinds = {
    'roadmap_released',
    'feedback_reply',
    'chat_reply',
    'offer',
  };

  final String id;
  final String kind;
  final String? title;
  final String? body;
  final String? deepLink;
  final Map<String, Object?> payload;
  final DateTime? createdAt;

  bool get showsBanner => bannerKinds.contains(kind);

  bool get isChat => kind == 'chat_reply';

  FeedDeskLink? get link {
    final type = FeedDeskLinkType.fromWire(payload['type']);
    final id = asString(payload['id']);
    if (type != null) {
      return FeedDeskLink(type: type, id: id, messageId: this.id);
    }
    final uri = deepLink == null ? null : Uri.tryParse(deepLink!);
    final parsed = uri == null ? null : FeedDeskLink.fromUri(uri);
    return parsed == null
        ? null
        : FeedDeskLink(type: parsed.type, id: parsed.id, messageId: this.id);
  }

  bool matches(FeedDeskLink target) {
    if (target.messageId != null && target.messageId == id) return true;
    final own = link;
    return own != null && own.type == target.type && own.id == target.id;
  }

  factory InboxItem.fromJson(Map<String, Object?> json) => InboxItem(
    id: asString(json['id']) ?? '',
    kind: asString(json['kind']) ?? '',
    title: asString(json['title']),
    body: asString(json['body']),
    deepLink: asString(json['deepLink']),
    payload: asMap(json['payload']),
    createdAt: asDate(json['createdAt']),
  );
}
