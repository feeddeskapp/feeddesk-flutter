import 'dart:async';
import 'dart:math' as math;

import 'package:sensors_plus/sensors_plus.dart';

typedef AccelerationSource = Stream<List<double>> Function();

class ShakeDetector {
  ShakeDetector({
    required this.onShake,
    AccelerationSource? source,
    this.thresholdG = 2.6,
    this.requiredPeaks = 2,
    this.window = const Duration(milliseconds: 700),
    this.cooldown = const Duration(seconds: 2),
    this.minPeakGap = const Duration(milliseconds: 120),
    DateTime Function()? clock,
  }) : _source = source ?? _defaultSource,
       _clock = clock ?? DateTime.now;

  final void Function() onShake;
  final AccelerationSource _source;
  final double thresholdG;
  final int requiredPeaks;
  final Duration window;
  final Duration cooldown;
  final Duration minPeakGap;
  final DateTime Function() _clock;

  StreamSubscription<List<double>>? _subscription;
  final List<DateTime> _peaks = [];
  DateTime? _lastShake;

  bool get isRunning => _subscription != null;

  static Stream<List<double>> _defaultSource() => accelerometerEventStream(
    samplingPeriod: SensorInterval.uiInterval,
  ).map((e) => [e.x, e.y, e.z]);

  void start() {
    if (_subscription != null) return;
    try {
      _subscription = _source().listen(
        handle,
        onError: (Object _) => stop(),
        cancelOnError: true,
      );
    } catch (_) {
      _subscription = null;
    }
  }

  void stop() {
    _subscription?.cancel();
    _subscription = null;
    _peaks.clear();
  }

  void handle(List<double> axes) {
    final g =
        math.sqrt(axes[0] * axes[0] + axes[1] * axes[1] + axes[2] * axes[2]) /
        9.80665;
    if (g < thresholdG) return;
    final now = _clock();
    if (_lastShake != null && now.difference(_lastShake!) < cooldown) return;
    _peaks.removeWhere((t) => now.difference(t) > window);
    if (_peaks.isNotEmpty && now.difference(_peaks.last) < minPeakGap) return;
    _peaks.add(now);
    if (_peaks.length >= requiredPeaks) {
      _peaks.clear();
      _lastShake = now;
      onShake();
    }
  }
}
