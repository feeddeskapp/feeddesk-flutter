import 'dart:convert';
import 'dart:typed_data';

import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_tabs_test.dart' show pumpTabs;

class _FakeMediaPicker implements FeedDeskMediaPicker {
  List<FeedDeskAttachment> images = const [];
  FeedDeskAttachment? pdf;
  int? requestedLimit;

  @override
  Future<List<FeedDeskAttachment>> pickImages(
    BuildContext context, {
    required int limit,
  }) async {
    requestedLimit = limit;
    return images;
  }

  @override
  Future<FeedDeskAttachment?> pickPdf(BuildContext context) async => pdf;
}

final _pdfBytes = Uint8List.fromList('%PDF-1.7 test'.codeUnits);

Future<void> _choose(WidgetTester tester, String option) async {
  await tester.tap(find.byKey(const ValueKey('feeddesk.chat.attach')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('feeddesk.chat.attach.$option')));
  await tester.pumpAndSettle();
}

void main() {
  final tr = FeedDeskStrings('tr');

  testWidgets('without a media picker only the screenshot is offered', (
    tester,
  ) async {
    final env = await pumpTabs(tester);
    env.client.openChat();
    await tester.pumpAndSettle();
    await _choose(tester, 'screenshot');
    expect(find.text(tr.t('chat.attachmentFailed')), findsOneWidget);
    expect(find.text(tr.t('chat.attachPhoto')), findsNothing);
  });

  testWidgets('the attach button offers photo and PDF in one sheet', (
    tester,
  ) async {
    final picker = _FakeMediaPicker()..pdf = FeedDeskAttachment.pdf(_pdfBytes);
    final env = await pumpTabs(tester, mediaPicker: picker);
    env.client.openChat();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('feeddesk.chat.attach')));
    await tester.pumpAndSettle();
    expect(find.text(tr.t('chat.attachPhoto')), findsOneWidget);
    expect(find.text(tr.t('chat.attachPdf')), findsOneWidget);
    expect(find.text(tr.t('action.cancel')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('feeddesk.chat.attach.pdf')));
    await tester.pumpAndSettle();

    expect(find.text('document.pdf'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('feeddesk.chat.input')),
      'Fatura',
    );
    await tester.tap(find.byKey(const ValueKey('feeddesk.chat.send')));
    await tester.pumpAndSettle();

    final upload = env.backend.requests.singleWhere(
      (r) => r.path == '/sdk/v1/attachments',
    );
    expect(upload.body, contains('name="kind"\r\n\r\nfile'));
    expect(upload.body, contains('application/pdf'));
  });

  testWidgets('feedback form attaches nothing by itself and adds a photo', (
    tester,
  ) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    );
    final picker = _FakeMediaPicker()
      ..images = [FeedDeskAttachment(bytes: png, fileName: 'gallery.png')];
    final env = await pumpTabs(tester, mediaPicker: picker);
    env.client.log('sync failed', FeedDeskLogLevel.error);
    env.client.show(type: FeedbackType.bug);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('feeddesk.attachment.remove')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('feeddesk.photo.add')));
    await tester.pumpAndSettle();
    expect(picker.requestedLimit, 1);
    expect(
      find.byKey(const ValueKey('feeddesk.attachment.remove')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('feeddesk.message')),
      'Fotoğraf ekli',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('feeddesk.send')));
    await tester.tap(find.byKey(const ValueKey('feeddesk.send')));
    await tester.pumpAndSettle();

    final upload = env.backend.requests.singleWhere(
      (r) => r.path == '/sdk/v1/attachments',
    );
    expect(upload.body, contains('name="kind"\r\n\r\nimage'));
    expect(upload.body, contains('gallery.png'));
  });

  testWidgets('chat messages carry the captured logs', (tester) async {
    final env = await pumpTabs(tester);
    env.client.log('sync failed', FeedDeskLogLevel.error);
    env.client.openChat();
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('feeddesk.chat.input')),
      'Hata var',
    );
    await tester.tap(find.byKey(const ValueKey('feeddesk.chat.send')));
    await tester.pumpAndSettle();

    final sent = env.backend.requests.singleWhere(
      (r) => r.path == '/sdk/v1/chat/messages' && r.request.method == 'POST',
    );
    final logs = (jsonDecode(sent.body) as Map)['logs'] as Map;
    expect((logs['console'] as List).single['message'], 'sync failed');
  });

  testWidgets('photos are limited to free slots and bad files show an error', (
    tester,
  ) async {
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
    );
    final picker = _FakeMediaPicker()
      ..images = [
        FeedDeskAttachment(bytes: png, fileName: 'a.png'),
        FeedDeskAttachment(
          bytes: png,
          mimeType: 'image/gif',
          fileName: 'b.gif',
        ),
      ];
    final env = await pumpTabs(tester, mediaPicker: picker);
    env.client.openChat();
    await tester.pumpAndSettle();

    await _choose(tester, 'photo');
    expect(picker.requestedLimit, 5);
    expect(find.byType(Image), findsWidgets);
    expect(find.text(tr.t('chat.attachmentFailed')), findsOneWidget);

    picker.images = [FeedDeskAttachment(bytes: png, fileName: 'c.png')];
    await _choose(tester, 'photo');
    expect(picker.requestedLimit, 4);
    expect(find.text(tr.t('chat.attachmentFailed')), findsNothing);
  });
}
