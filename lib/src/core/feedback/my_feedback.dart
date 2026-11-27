import '../api_client.dart';
import '../board/board_models.dart';
import '../json.dart';
import '../session.dart';

class MyFeedbackItem {
  const MyFeedbackItem({
    required this.id,
    required this.type,
    required this.status,
    this.number,
    this.title,
    this.preview = '',
    this.message,
    this.createdAt,
    this.updatedAt,
    this.replyCount = 0,
    this.roadmapItem,
    this.mergedIntoNumber,
    this.comments = const [],
  });

  final String id;
  final int? number;
  final String type;
  final String status;
  final String? title;
  final String preview;
  final String? message;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final int replyCount;
  final RoadmapRef? roadmapItem;
  final int? mergedIntoNumber;
  final List<BoardComment> comments;

  String get displayTitle {
    final explicit = title?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    return (message ?? preview).split('\n').first;
  }

  factory MyFeedbackItem.fromJson(Map<String, Object?> json) {
    final comments = asMapList(
      json['comments'],
    ).map(BoardComment.fromJson).toList();
    return MyFeedbackItem(
      id: asString(json['id']) ?? '',
      number: asIntOrNull(json['number']),
      type: asString(json['type']) ?? 'general',
      status: asString(json['status']) ?? 'new',
      title: asString(json['title']),
      preview: asString(json['preview']) ?? asString(json['message']) ?? '',
      message: asString(json['message']),
      createdAt: asDate(json['createdAt']),
      updatedAt: asDate(json['updatedAt']),
      replyCount: asIntOrNull(json['replyCount']) ?? comments.length,
      roadmapItem: RoadmapRef.fromJson(json['roadmapItem']),
      mergedIntoNumber: asIntOrNull(asMapOrNull(json['mergedInto'])?['number']),
      comments: comments,
    );
  }
}

abstract interface class MyFeedbackApi {
  Future<List<MyFeedbackItem>> list();

  Future<MyFeedbackItem> item(String id);
}

class RestMyFeedbackApi implements MyFeedbackApi {
  RestMyFeedbackApi({required this.api, required this.session});

  final FeedDeskApiClient api;
  final SessionManager session;

  @override
  Future<List<MyFeedbackItem>> list() async {
    final json = await session.authorized(
      (token) => api.request('GET', '/feedback', token: token),
    );
    return asMapList(json['items']).map(MyFeedbackItem.fromJson).toList();
  }

  @override
  Future<MyFeedbackItem> item(String id) async => MyFeedbackItem.fromJson(
    await session.authorized(
      (token) => api.request(
        'GET',
        '/feedback/${Uri.encodeComponent(id)}',
        token: token,
      ),
    ),
  );
}
