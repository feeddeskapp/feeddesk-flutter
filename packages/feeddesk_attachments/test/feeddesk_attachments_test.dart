import 'dart:typed_data';

import 'package:feeddesk_attachments/feeddesk_attachments.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(List<int> head) => Uint8List.fromList([...head, 0, 0, 0, 0]);

void main() {
  test('sniffs the formats the FeedDesk API accepts', () {
    expect(sniffImageMimeType(_bytes([0x89, 0x50, 0x4E, 0x47])), 'image/png');
    expect(sniffImageMimeType(_bytes([0xFF, 0xD8, 0xFF])), 'image/jpeg');
    expect(
      sniffImageMimeType(
        Uint8List.fromList('RIFF\x00\x00\x00\x00WEBPVP8 '.codeUnits),
      ),
      'image/webp',
    );
    expect(sniffImageMimeType(Uint8List.fromList('GIF89a'.codeUnits)), isNull);
    expect(isPdf(Uint8List.fromList('%PDF-1.4'.codeUnits)), isTrue);
    expect(isPdf(Uint8List.fromList('%PDX-1.4'.codeUnits)), isFalse);
  });

  testWidgets('pickPdf asks for PDFs and returns a file attachment', (
    tester,
  ) async {
    List<XTypeGroup>? asked;
    final picker = FeedDeskAttachments(
      fileOpener: (groups) async {
        asked = groups;
        return XFile.fromData(
          Uint8List.fromList('%PDF-1.7'.codeUnits),
          path: '/tmp/fatura.pdf',
        );
      },
    );
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));

    final attachment = await picker.pickPdf(context);
    expect(asked!.single.extensions, ['pdf']);
    expect(attachment!.mimeType, 'application/pdf');
    expect(attachment.kind, 'file');
    expect(attachment.fileName, 'fatura.pdf');
    expect(attachment.isAccepted, isTrue);
  });

  testWidgets('a renamed non-PDF file is not accepted', (tester) async {
    final picker = FeedDeskAttachments(
      fileOpener: (_) async =>
          XFile.fromData(Uint8List.fromList('hello'.codeUnits), name: 'x.pdf'),
    );
    await tester.pumpWidget(const SizedBox());
    final attachment = await picker.pickPdf(
      tester.element(find.byType(SizedBox)),
    );
    expect(attachment!.isAccepted, isFalse);
  });

  testWidgets('a cancelled PDF picker returns null', (tester) async {
    final picker = FeedDeskAttachments(fileOpener: (_) async => null);
    await tester.pumpWidget(const SizedBox());
    expect(await picker.pickPdf(tester.element(find.byType(SizedBox))), isNull);
  });
}
