import 'package:flutter/widgets.dart';

import '../feeddesk.dart';

typedef ScreenNameExtractor = String? Function(Route<dynamic> route);

class FeedDeskNavigatorObserver extends NavigatorObserver {
  FeedDeskNavigatorObserver({this.nameExtractor, this.onScreen});

  final ScreenNameExtractor? nameExtractor;
  final void Function(String name)? onScreen;

  String? _nameOf(Route<dynamic>? route) {
    if (route == null || route is! PageRoute) return null;
    final custom = nameExtractor?.call(route);
    if (custom != null && custom.isNotEmpty) return custom;
    final name = route.settings.name;
    return name == null || name.isEmpty ? null : name;
  }

  void _report(Route<dynamic>? route) {
    final name = _nameOf(route);
    if (name == null) return;
    (onScreen ?? FeedDesk.setScreen)(name);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report(previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _report(newRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report(previousRoute);
}
