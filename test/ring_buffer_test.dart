import 'package:feeddesk_flutter/src/core/models.dart';
import 'package:feeddesk_flutter/src/core/ring_buffer.dart';
import 'package:feeddesk_flutter/src/core/telemetry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RingBuffer keeps only the last N items in order', () {
    final buffer = RingBuffer<int>(3);
    for (var i = 1; i <= 5; i++) {
      buffer.add(i);
    }
    expect(buffer.toList(), [3, 4, 5]);
    expect(buffer.length, 3);
    buffer.clear();
    expect(buffer.isEmpty, isTrue);
  });

  test('Telemetry caps logs and breadcrumbs at 50', () {
    final telemetry = Telemetry();
    for (var i = 0; i < 120; i++) {
      telemetry.log('log $i', FeedDeskLogLevel.info);
      telemetry.breadcrumb(BreadcrumbType.event, 'event $i');
    }
    expect(telemetry.logs, hasLength(50));
    expect(telemetry.logs.first.message, 'log 70');
    expect(telemetry.logs.last.message, 'log 119');
    expect(telemetry.breadcrumbs, hasLength(50));
    expect(telemetry.breadcrumbs.last.message, 'event 119');
  });

  test('Telemetry truncates long messages and tracks screens once', () {
    final telemetry = Telemetry();
    telemetry.log('x' * 5000, FeedDeskLogLevel.warn);
    expect(telemetry.logs.single.message.length, Telemetry.maxMessageLength);

    telemetry.screen('Home');
    telemetry.screen('Home');
    telemetry.screen('Payment');
    expect(telemetry.currentScreen, 'Payment');
    expect(telemetry.breadcrumbs.map((b) => b.message), ['Home', 'Payment']);
    expect(telemetry.breadcrumbs.first.type, BreadcrumbType.navigation);
  });
}
