import '../json.dart';

enum BoardSort {
  votes('votes'),
  newest('newest');

  const BoardSort(this.wireName);

  final String wireName;
}

class RoadmapRef {
  const RoadmapRef({required this.id, required this.title, this.status});

  final String id;
  final String title;
  final String? status;

  static RoadmapRef? fromJson(Object? value) {
    final json = asMapOrNull(value);
    if (json == null) return null;
    return RoadmapRef(
      id: asString(json['id']) ?? '',
      title: asString(json['title']) ?? '',
      status: asString(json['status']),
    );
  }
}

class BoardComment {
  const BoardComment({
    required this.id,
    required this.body,
    required this.fromTeam,
    this.createdAt,
    this.authorName,
  });

  final String id;
  final String body;
  final bool fromTeam;
  final DateTime? createdAt;
  final String? authorName;

  factory BoardComment.fromJson(Map<String, Object?> json) => BoardComment(
    id: asString(json['id']) ?? '',
    body: asString(json['body']) ?? '',
    fromTeam: asBool(json['fromTeam']),
    createdAt: asDate(json['createdAt']),
    authorName: asString(json['authorName']),
  );
}

class BoardItem {
  const BoardItem({
    required this.id,
    required this.title,
    required this.voteCount,
    required this.voted,
    required this.mine,
    this.number,
    this.description = '',
    this.status = 'new',
    this.createdAt,
    this.commentCount = 0,
    this.roadmapItem,
    this.comments,
  });

  final String id;
  final int? number;
  final String title;
  final String description;
  final String status;
  final int voteCount;
  final bool voted;
  final bool mine;
  final DateTime? createdAt;
  final int commentCount;
  final RoadmapRef? roadmapItem;
  final List<BoardComment>? comments;

  bool get canUnvote => !mine;

  BoardItem copyWith({int? voteCount, bool? voted}) => BoardItem(
    id: id,
    number: number,
    title: title,
    description: description,
    status: status,
    voteCount: voteCount ?? this.voteCount,
    voted: voted ?? this.voted,
    mine: mine,
    createdAt: createdAt,
    commentCount: commentCount,
    roadmapItem: roadmapItem,
    comments: comments,
  );

  factory BoardItem.fromJson(Map<String, Object?> json) {
    final comments = json['comments'];
    final description =
        asString(json['description']) ?? asString(json['message']) ?? '';
    return BoardItem(
      id: asString(json['id']) ?? '',
      number: asIntOrNull(json['number']),
      title: asString(json['title']) ?? description,
      description: description,
      status: asString(json['status']) ?? 'new',
      voteCount: asInt(json['voteCount']),
      voted: asBool(json['voted']),
      mine: asBool(json['mine']),
      createdAt: asDate(json['createdAt']),
      commentCount: asInt(json['commentCount']),
      roadmapItem: RoadmapRef.fromJson(json['roadmapItem']),
      comments: comments is List
          ? asMapList(comments).map(BoardComment.fromJson).toList()
          : null,
    );
  }
}

class BoardPage {
  const BoardPage({required this.items, this.nextCursor, this.total = 0});

  final List<BoardItem> items;
  final String? nextCursor;
  final int total;

  factory BoardPage.fromJson(Map<String, Object?> json) => BoardPage(
    items: asMapList(json['items']).map(BoardItem.fromJson).toList(),
    nextCursor: asString(json['nextCursor']),
    total: asInt(json['total']),
  );
}

class VoteResult {
  const VoteResult({
    required this.id,
    required this.voteCount,
    required this.voted,
  });

  final String id;
  final int voteCount;
  final bool voted;

  factory VoteResult.fromJson(Map<String, Object?> json) => VoteResult(
    id: asString(json['id']) ?? '',
    voteCount: asInt(json['voteCount']),
    voted: asBool(json['voted']),
  );
}

class RoadmapItem {
  const RoadmapItem({
    required this.id,
    required this.title,
    required this.status,
    this.description,
    this.releasedAt,
    this.voteCount = 0,
    this.feedbackCount = 0,
  });

  final String id;
  final String title;
  final String status;
  final String? description;
  final DateTime? releasedAt;
  final int voteCount;
  final int feedbackCount;

  factory RoadmapItem.fromJson(Map<String, Object?> json) => RoadmapItem(
    id: asString(json['id']) ?? '',
    title: asString(json['title']) ?? '',
    status: asString(json['status']) ?? 'planned',
    description: asString(json['description']),
    releasedAt: asDate(json['releasedAt']),
    voteCount: asInt(json['voteCount']),
    feedbackCount: asInt(json['feedbackCount']),
  );
}

class RoadmapColumn {
  const RoadmapColumn({required this.status, required this.items});

  static const statuses = ['planned', 'in_progress', 'released'];

  final String status;
  final List<RoadmapItem> items;

  static List<RoadmapColumn> listFromJson(Map<String, Object?> json) {
    final byStatus = {
      for (final column in asMapList(json['columns']))
        asString(column['status']) ?? '': asMapList(
          column['items'],
        ).map(RoadmapItem.fromJson).toList(),
    };
    return [
      for (final status in statuses)
        RoadmapColumn(status: status, items: byStatus[status] ?? const []),
    ];
  }
}

class ChangelogEntry {
  const ChangelogEntry({
    required this.id,
    required this.title,
    required this.body,
    this.version,
    this.publishedAt,
    this.roadmapItems = const [],
  });

  final String id;
  final String title;
  final String body;
  final String? version;
  final DateTime? publishedAt;
  final List<RoadmapRef> roadmapItems;

  factory ChangelogEntry.fromJson(Map<String, Object?> json) => ChangelogEntry(
    id: asString(json['id']) ?? '',
    title: asString(json['title']) ?? '',
    body: asString(json['body']) ?? '',
    version: asString(json['version']),
    publishedAt: asDate(json['publishedAt']),
    roadmapItems:
        (json['roadmapItems'] is List
                ? (json['roadmapItems'] as List).map(RoadmapRef.fromJson)
                : const <RoadmapRef?>[])
            .whereType<RoadmapRef>()
            .toList(),
  );
}
