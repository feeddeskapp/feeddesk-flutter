import 'dart:async';

import 'package:feeddesk_flutter/src/core/api_client.dart';
import 'package:feeddesk_flutter/src/core/board/board_api.dart';
import 'package:feeddesk_flutter/src/core/board/board_controller.dart';
import 'package:feeddesk_flutter/src/core/board/board_models.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeBoardApi implements BoardApi {
  FakeBoardApi(this.items);

  List<BoardItem> items;
  final List<(String, bool)> votes = [];
  final List<({BoardSort sort, String? query, String? cursor})> listCalls = [];
  Completer<VoteResult>? pendingVote;
  Object? voteError;

  @override
  Future<BoardPage> list({
    BoardSort sort = BoardSort.votes,
    String? query,
    String? cursor,
    int limit = 20,
  }) async {
    listCalls.add((sort: sort, query: query, cursor: cursor));
    final start = cursor == null ? 0 : int.parse(cursor);
    final page = items.skip(start).take(limit).toList();
    final next = start + limit < items.length ? '${start + limit}' : null;
    return BoardPage(items: page, nextCursor: next, total: items.length);
  }

  @override
  Future<BoardItem> item(String id) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<VoteResult> vote(String id, {required bool value}) {
    votes.add((id, value));
    if (voteError != null) return Future.error(voteError!);
    final completer = pendingVote = Completer<VoteResult>();
    return completer.future;
  }

  @override
  Future<List<ChangelogEntry>> changelog() async => const [];

  @override
  Future<List<RoadmapColumn>> roadmap() async => const [];
}

BoardItem item(
  String id, {
  int votes = 3,
  bool voted = false,
  bool mine = false,
}) => BoardItem(
  id: id,
  title: 'Item $id',
  voteCount: votes,
  voted: voted,
  mine: mine,
);

void main() {
  test('vote is applied optimistically and confirmed by the server', () async {
    final api = FakeBoardApi([item('a'), item('b')]);
    final controller = BoardController(api);
    await controller.refresh();

    final future = controller.toggleVote(controller.items.first);
    expect(controller.itemById('a')!.voted, isTrue);
    expect(controller.itemById('a')!.voteCount, 4);
    expect(controller.isVoting('a'), isTrue);
    expect(api.votes, [('a', true)]);

    expect(
      await controller.toggleVote(controller.items.first),
      VoteOutcome.ignored,
    );
    expect(api.votes.length, 1);

    api.pendingVote!.complete(
      const VoteResult(id: 'a', voteCount: 10, voted: true),
    );
    expect(await future, VoteOutcome.applied);
    expect(controller.itemById('a')!.voteCount, 10);
    expect(controller.isVoting('a'), isFalse);
  });

  test('failed vote reverts to the previous state', () async {
    final api = FakeBoardApi([item('a', votes: 5, voted: true)])
      ..voteError = const FeedDeskNetworkException('offline');
    final controller = BoardController(api);
    await controller.refresh();

    final changes = <BoardItem>[];
    final outcome = await controller.toggleVote(
      controller.items.single,
      onChange: changes.add,
    );

    expect(outcome, VoteOutcome.reverted);
    expect(api.votes, [('a', false)]);
    expect(changes.first.voted, isFalse);
    expect(changes.first.voteCount, 4);
    expect(controller.items.single.voted, isTrue);
    expect(controller.items.single.voteCount, 5);
  });

  test('author cannot remove the automatic vote', () async {
    final api = FakeBoardApi([item('mine', votes: 1, voted: true, mine: true)]);
    final controller = BoardController(api);
    await controller.refresh();

    final outcome = await controller.toggleVote(controller.items.single);

    expect(outcome, VoteOutcome.ignored);
    expect(api.votes, isEmpty);
    expect(controller.items.single.voted, isTrue);
    expect(controller.items.single.voteCount, 1);
  });

  test('pagination appends unique items and search resets the list', () async {
    final api = FakeBoardApi([for (var i = 0; i < 5; i++) item('$i')]);
    final controller = BoardController(api, pageSize: 2);
    await controller.refresh();
    expect(controller.items.map((e) => e.id), ['0', '1']);
    expect(controller.hasMore, isTrue);

    await controller.loadMore();
    await controller.loadMore();
    expect(controller.items.map((e) => e.id), ['0', '1', '2', '3', '4']);
    expect(controller.hasMore, isFalse);

    controller.setSort(BoardSort.newest);
    await Future<void>.delayed(Duration.zero);
    expect(api.listCalls.last.sort, BoardSort.newest);
    expect(controller.items.length, 2);

    controller.setQuery('  dark ');
    await Future<void>.delayed(Duration.zero);
    expect(api.listCalls.last.query, 'dark');
    expect(api.listCalls.last.cursor, isNull);
  });
}
