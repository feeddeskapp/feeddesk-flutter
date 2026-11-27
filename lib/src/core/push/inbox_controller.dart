import 'dart:async';

import 'package:flutter/foundation.dart';

import 'engagement_api.dart';
import 'feeddesk_link.dart';
import 'inbox_models.dart';

class InboxController {
  InboxController(
    this.api, {
    DateTime Function()? clock,
    this.minInterval = const Duration(seconds: 60),
  }) : _clock = clock ?? DateTime.now;

  final EngagementApi api;
  final Duration minInterval;
  final DateTime Function() _clock;

  final ValueNotifier<List<InboxItem>> items = ValueNotifier(const []);
  final ValueNotifier<InboxItem?> banner = ValueNotifier(null);

  DateTime? _lastFetch;
  Future<void>? _inFlight;
  final Set<String> _seen = {};

  Future<void> refresh({bool force = false}) {
    final last = _lastFetch;
    if (!force && last != null && _clock().difference(last) < minInterval) {
      return Future.value();
    }
    return _inFlight ??= _fetch().whenComplete(() => _inFlight = null);
  }

  Future<void> _fetch() async {
    _lastFetch = _clock();
    try {
      final fetched = await api.inbox();
      _set(fetched.where((item) => !_seen.contains(item.id)).toList());
    } catch (_) {}
  }

  void _set(List<InboxItem> next) {
    items.value = List.unmodifiable(next);
    banner.value = next.where((item) => item.showsBanner).firstOrNull;
  }

  Future<void> markSeen(Iterable<String> ids) async {
    final list = ids.where((id) => id.isNotEmpty).toSet().toList();
    if (list.isEmpty) return;
    _seen.addAll(list);
    _set(items.value.where((item) => !list.contains(item.id)).toList());
    try {
      await api.markSeen(list);
    } catch (_) {}
  }

  Future<void> markLinkSeen(FeedDeskLink link) {
    final ids = <String>{
      if (link.messageId != null) link.messageId!,
      ...items.value.where((item) => item.matches(link)).map((item) => item.id),
    };
    return markSeen(ids);
  }

  void forgetChat(String conversationId) {
    final remaining = items.value
        .where((item) => !(item.isChat && item.payload['id'] == conversationId))
        .toList();
    if (remaining.length == items.value.length) return;
    for (final item in items.value) {
      if (!remaining.contains(item)) _seen.add(item.id);
    }
    _set(remaining);
  }

  void clear() {
    _seen.clear();
    _lastFetch = null;
    _set(const []);
  }

  void dispose() {
    items.dispose();
    banner.dispose();
  }
}
