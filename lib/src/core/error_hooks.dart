import 'package:flutter/foundation.dart';

import 'models.dart';
import 'telemetry.dart';

class ErrorHooks {
  ErrorHooks._();

  static Telemetry? _target;
  static bool _installed = false;

  static bool get isInstalled => _installed;

  static void install(Telemetry telemetry) {
    _target = telemetry;
    if (_installed) return;
    _installed = true;

    final previousFlutter = FlutterError.onError;
    FlutterError.onError = (details) {
      _record(details.exceptionAsString(), details.stack);
      previousFlutter?.call(details);
    };

    final dispatcher = PlatformDispatcher.instance;
    final previousPlatform = dispatcher.onError;
    dispatcher.onError = (error, stack) {
      _record(error.toString(), stack);
      return previousPlatform?.call(error, stack) ?? false;
    };
  }

  static void detach(Telemetry telemetry) {
    if (identical(_target, telemetry)) _target = null;
  }

  static void _record(String message, StackTrace? stack) {
    final telemetry = _target;
    if (telemetry == null) return;
    final frames = stack?.toString().split('\n').take(8).join('\n');
    final text = frames == null || frames.isEmpty
        ? message
        : '$message\n$frames';
    telemetry.log(text, FeedDeskLogLevel.error);
    telemetry.breadcrumb(BreadcrumbType.log, message);
  }
}
