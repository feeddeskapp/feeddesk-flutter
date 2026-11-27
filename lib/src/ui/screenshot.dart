import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

enum ScreenshotStatus { idle, capturing, ready, failed }

class ScreenshotState {
  const ScreenshotState._(this.status, [this.image, this.png]);

  const ScreenshotState.idle() : this._(ScreenshotStatus.idle);

  const ScreenshotState.capturing() : this._(ScreenshotStatus.capturing);

  const ScreenshotState.failed() : this._(ScreenshotStatus.failed);

  const ScreenshotState.ready(ui.Image image, Uint8List png)
    : this._(ScreenshotStatus.ready, image, png);

  final ScreenshotStatus status;
  final ui.Image? image;
  final Uint8List? png;
}

class ScreenshotCapturer {
  const ScreenshotCapturer._();

  static const maxBytes = 10 * 1024 * 1024;

  static Future<ScreenshotState> capture(
    RenderRepaintBoundary? boundary, {
    double pixelRatio = 2,
  }) async {
    if (boundary == null || !boundary.attached) {
      return const ScreenshotState.failed();
    }
    try {
      await SchedulerBinding.instance.endOfFrame;
      var ratio = math.min(pixelRatio, 3.0);
      while (true) {
        final image = await boundary.toImage(pixelRatio: ratio);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) return const ScreenshotState.failed();
        final bytes = data.buffer.asUint8List();
        if (bytes.lengthInBytes <= maxBytes || ratio <= 1) {
          return ScreenshotState.ready(image, bytes);
        }
        image.dispose();
        ratio = math.max(1, ratio - 1);
      }
    } catch (_) {
      return const ScreenshotState.failed();
    }
  }
}
