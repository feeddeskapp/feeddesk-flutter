import 'package:feeddesk_flutter/src/platform/shake_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('two strong peaks inside the window trigger once, then cooldown', () {
    var now = DateTime(2026);
    var shakes = 0;
    final detector = ShakeDetector(
      onShake: () => shakes++,
      source: () => const Stream.empty(),
      clock: () => now,
    );
    const strong = [30.0, 0.0, 0.0];
    const calm = [0.0, 0.0, 9.8];

    detector.handle(calm);
    detector.handle(strong);
    now = now.add(const Duration(milliseconds: 50));
    detector.handle(strong);
    expect(shakes, 0);
    now = now.add(const Duration(milliseconds: 200));
    detector.handle(strong);
    expect(shakes, 1);

    now = now.add(const Duration(milliseconds: 300));
    detector.handle(strong);
    now = now.add(const Duration(milliseconds: 200));
    detector.handle(strong);
    expect(shakes, 1);

    now = now.add(const Duration(seconds: 3));
    detector.handle(strong);
    now = now.add(const Duration(milliseconds: 200));
    detector.handle(strong);
    expect(shakes, 2);
  });
}
