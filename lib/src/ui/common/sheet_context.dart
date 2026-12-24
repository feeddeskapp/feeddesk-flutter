import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../feeddesk_client.dart';
import '../../i18n/feeddesk_strings.dart';
import '../screenshot.dart';

class FeedDeskBackController {
  final List<bool Function()> _handlers = [];

  void add(bool Function() handler) => _handlers.add(handler);

  void remove(bool Function() handler) => _handlers.remove(handler);

  bool handleBack() {
    for (final handler in _handlers.reversed.toList()) {
      if (handler()) return true;
    }
    return false;
  }
}

class FeedDeskSheetContext extends InheritedWidget {
  const FeedDeskSheetContext({
    super.key,
    required this.client,
    required this.strings,
    required this.onClose,
    required this.back,
    required this.captureScreenshot,
    required super.child,
  });

  final FeedDeskClient client;
  final FeedDeskStrings strings;
  final VoidCallback onClose;
  final FeedDeskBackController back;
  final Future<ScreenshotState> Function() captureScreenshot;

  static FeedDeskSheetContext of(BuildContext context) {
    final result = context
        .dependOnInheritedWidgetOfExactType<FeedDeskSheetContext>();
    assert(result != null, 'FeedDeskSheetContext not found');
    return result!;
  }

  @override
  bool updateShouldNotify(FeedDeskSheetContext oldWidget) =>
      client != oldWidget.client ||
      strings.locale != oldWidget.strings.locale ||
      strings.requestedTag != oldWidget.strings.requestedTag;
}

String errorMessageKey(Object? error) => switch (error) {
  FeedDeskNetworkException() => 'error.offline',
  FeedDeskApiException(isUnavailable: true) => 'error.unavailable',
  _ => 'error.generic',
};

String formatDate(BuildContext context, DateTime? date) {
  if (date == null) return '';
  return MaterialLocalizations.of(context).formatMediumDate(date);
}

String formatDateTime(BuildContext context, DateTime date) {
  final material = MaterialLocalizations.of(context);
  final now = DateTime.now();
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(date),
    alwaysUse24HourFormat:
        MediaQuery.maybeAlwaysUse24HourFormatOf(context) ?? false,
  );
  final sameDay =
      now.year == date.year && now.month == date.month && now.day == date.day;
  return sameDay ? time : '${material.formatShortMonthDay(date)} $time';
}
