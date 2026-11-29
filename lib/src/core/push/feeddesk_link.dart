import '../json.dart';

enum FeedDeskLinkType {
  chat('chat'),
  roadmap('roadmap'),
  feedback('feedback'),
  changelog('changelog'),
  survey('survey'),
  offer('offer');

  const FeedDeskLinkType(this.wireName);

  final String wireName;

  static FeedDeskLinkType? fromWire(Object? value) {
    for (final type in values) {
      if (type.wireName == value) return type;
    }
    return null;
  }
}

class FeedDeskLink {
  const FeedDeskLink({required this.type, this.id, this.messageId});

  static const scheme = 'feeddesk';

  final FeedDeskLinkType type;
  final String? id;
  final String? messageId;

  Uri get uri => Uri(scheme: scheme, host: type.wireName, pathSegments: [?id]);

  static FeedDeskLink? fromUri(Uri uri) {
    if (uri.scheme.toLowerCase() != scheme) return null;
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    var typeName = uri.host;
    if (typeName.isEmpty && segments.isNotEmpty) {
      typeName = segments.removeAt(0);
    }
    final type = FeedDeskLinkType.fromWire(typeName.toLowerCase());
    if (type == null) return null;
    return FeedDeskLink(
      type: type,
      id: segments.isEmpty ? null : segments.first,
      messageId: uri.queryParameters['messageId'],
    );
  }

  static FeedDeskLink? fromNotification(Map<Object?, Object?> data) {
    final payload = notificationPayload(data);
    if (payload == null) return null;
    final deepLink = asString(payload['deepLink']);
    final fromUri = deepLink == null ? null : Uri.tryParse(deepLink);
    final linked = fromUri == null ? null : FeedDeskLink.fromUri(fromUri);
    final type = FeedDeskLinkType.fromWire(payload['type']) ?? linked?.type;
    if (type == null) return null;
    final id = asString(payload['id']) ?? linked?.id;
    return FeedDeskLink(
      type: type,
      id: id == null || id.isEmpty ? null : id,
      messageId: asString(payload['messageId']) ?? linked?.messageId,
    );
  }

  static Map<String, Object?>? notificationPayload(Map<Object?, Object?> data) {
    final direct = decodeJsonObject(data['feeddesk']);
    if (direct != null) return direct;
    for (final key in const ['data', 'userInfo', 'custom']) {
      final nested = decodeJsonObject(data[key]);
      if (nested != null) {
        final inner = decodeJsonObject(nested['feeddesk']);
        if (inner != null) return inner;
      }
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is FeedDeskLink &&
      other.type == type &&
      other.id == id &&
      other.messageId == messageId;

  @override
  int get hashCode => Object.hash(type, id, messageId);

  @override
  String toString() => 'FeedDeskLink(${type.wireName}, $id, $messageId)';
}
