import 'package:flutter/foundation.dart';

import 'board_api.dart';
import 'board_models.dart';

enum VoteOutcome { applied, reverted, ignored }

class BoardController extends ChangeNotifier {
  BoardController(this.api, {this.pageSize = 20});

  final BoardApi api;
  final int pageSize;

  List<BoardItem> _items = const [];
  BoardSort _sort = BoardSort.votes;
  String _query = '';
  String? _cursor;
  bool _loading = false;
  bool _loadingMore = false;
  bool _loaded = false;
  Object? _error;
  int _generation = 0;
  int _total = 0;
  final Set<String> _voting = {};
  bool _disposed = false;

  List<BoardItem> get items => _items;
  BoardSort get sort => _sort;
  String get query => _query;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  bool get loaded => _loaded;
  bool get hasMore => _cursor != null;
  Object? get error => _error;
  int get total => _total;

  bool isVoting(String id) => _voting.contains(id);

  BoardItem? itemById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  void setSort(BoardSort sort) {
    if (sort == _sort) return;
    _sort = sort;
    refresh();
  }

  void setQuery(String query) {
    final trimmed = query.trim();
    if (trimmed == _query) return;
    _query = trimmed;
    refresh();
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    _loading = true;
    _error = null;
    _notify();
    try {
      final page = await api.list(sort: _sort, query: _query, limit: pageSize);
      if (generation != _generation) return;
      _items = page.items;
      _cursor = page.nextCursor;
      _total = page.total;
      _loaded = true;
    } catch (error) {
      if (generation != _generation) return;
      _error = error;
    } finally {
      if (generation == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  Future<void> loadMore() async {
    final cursor = _cursor;
    if (cursor == null || _loading || _loadingMore) return;
    final generation = _generation;
    _loadingMore = true;
    _notify();
    try {
      final page = await api.list(
        sort: _sort,
        query: _query,
        cursor: cursor,
        limit: pageSize,
      );
      if (generation != _generation) return;
      final known = _items.map((e) => e.id).toSet();
      _items = [..._items, ...page.items.where((e) => !known.contains(e.id))];
      _cursor = page.nextCursor;
      _total = page.total;
    } catch (error) {
      if (generation == _generation) _error = error;
    } finally {
      _loadingMore = false;
      _notify();
    }
  }

  void upsert(BoardItem item) {
    final index = _items.indexWhere((e) => e.id == item.id);
    if (index < 0) return;
    _items = [..._items]..[index] = item;
    _notify();
  }

  Future<VoteOutcome> toggleVote(
    BoardItem item, {
    ValueChanged<BoardItem>? onChange,
  }) async {
    final current = itemById(item.id) ?? item;
    if (_voting.contains(current.id)) return VoteOutcome.ignored;
    final value = !current.voted;
    if (!value && !current.canUnvote) return VoteOutcome.ignored;
    _voting.add(current.id);
    final optimistic = current.copyWith(
      voted: value,
      voteCount: (current.voteCount + (value ? 1 : -1)).clamp(0, 1 << 31),
    );
    _replace(optimistic);
    onChange?.call(optimistic);
    try {
      final result = await api.vote(current.id, value: value);
      final confirmed = optimistic.copyWith(
        voteCount: result.voteCount,
        voted: result.voted,
      );
      _replace(confirmed);
      onChange?.call(confirmed);
      return VoteOutcome.applied;
    } catch (_) {
      _replace(current);
      onChange?.call(current);
      return VoteOutcome.reverted;
    } finally {
      _voting.remove(current.id);
      _notify();
    }
  }

  void _replace(BoardItem item) {
    final index = _items.indexWhere((e) => e.id == item.id);
    if (index >= 0) _items = [..._items]..[index] = item;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
