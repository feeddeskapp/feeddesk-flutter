import '../api_client.dart';
import '../session.dart';
import 'board_models.dart';

abstract interface class BoardApi {
  Future<BoardPage> list({
    BoardSort sort = BoardSort.votes,
    String? query,
    String? cursor,
    int limit = 20,
  });

  Future<BoardItem> item(String id);

  Future<VoteResult> vote(String id, {required bool value});

  Future<List<RoadmapColumn>> roadmap();

  Future<List<ChangelogEntry>> changelog();
}

class RestBoardApi implements BoardApi {
  RestBoardApi({required this.api, required this.session});

  final FeedDeskApiClient api;
  final SessionManager session;

  Future<Map<String, Object?>> _call(
    String method,
    String path, {
    Map<String, String>? query,
  }) => session.authorized(
    (token) => api.request(method, path, token: token, query: query),
  );

  @override
  Future<BoardPage> list({
    BoardSort sort = BoardSort.votes,
    String? query,
    String? cursor,
    int limit = 20,
  }) async {
    final q = query?.trim();
    final json = await _call(
      'GET',
      '/board',
      query: {
        'sort': sort.wireName,
        'limit': '$limit',
        if (q != null && q.isNotEmpty) 'q': q,
        'cursor': ?cursor,
      },
    );
    return BoardPage.fromJson(json);
  }

  @override
  Future<BoardItem> item(String id) async => BoardItem.fromJson(
    await _call('GET', '/board/${Uri.encodeComponent(id)}'),
  );

  @override
  Future<VoteResult> vote(String id, {required bool value}) async =>
      VoteResult.fromJson(
        await _call(
          value ? 'POST' : 'DELETE',
          '/board/${Uri.encodeComponent(id)}/vote',
        ),
      );

  @override
  Future<List<RoadmapColumn>> roadmap() async =>
      RoadmapColumn.listFromJson(await _call('GET', '/roadmap'));

  @override
  Future<List<ChangelogEntry>> changelog() async {
    final json = await _call('GET', '/changelog');
    final items = json['items'];
    if (items is! List) return const [];
    return items
        .whereType<Map>()
        .map((e) => ChangelogEntry.fromJson(e.cast<String, Object?>()))
        .toList();
  }
}
