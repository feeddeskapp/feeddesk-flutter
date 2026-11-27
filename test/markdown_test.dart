import 'package:feeddesk_flutter/src/core/markdown/markdown_parser.dart';
import 'package:feeddesk_flutter/src/ui/markdown/markdown_view.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MarkdownParser', () {
    test('blocks: headings, lists, quotes, code, rules and paragraphs', () {
      final blocks = MarkdownParser.parse('''
# Sürüm 2.0
Yeni **koyu tema** ve _hızlı_ arama.
İkinci satır.

- Birinci
- İkinci
  devamı

1. Adım
2. Adım

> Not: beta

```
final x = 1;
```

---
''');
      expect(blocks[0], isA<MdHeading>());
      expect((blocks[0] as MdHeading).level, 1);
      final paragraph = blocks[1] as MdParagraph;
      expect(
        paragraph.spans.map((s) => s.text).join(),
        'Yeni koyu tema ve hızlı arama. İkinci satır.',
      );
      expect(paragraph.spans[1].bold, isTrue);
      expect(paragraph.spans[3].italic, isTrue);
      final bullets = blocks[2] as MdList;
      expect(bullets.ordered, isFalse);
      expect(bullets.items.length, 2);
      expect(bullets.items[1].single.text, 'İkinci devamı');
      final ordered = blocks[3] as MdList;
      expect(ordered.ordered, isTrue);
      expect(ordered.items.length, 2);
      expect(blocks[4], isA<MdQuote>());
      expect((blocks[5] as MdCodeBlock).text, 'final x = 1;');
      expect(blocks[6], isA<MdRule>());
    });

    test('inline: nested emphasis, code and escapes', () {
      final spans = MarkdownParser.inline(
        r'*a **b** c* `**x**` \*lit\* snake_case_name',
      );
      expect(spans[0].italic, isTrue);
      expect(spans[0].bold, isFalse);
      expect(spans[1].text, 'b');
      expect(spans[1].bold && spans[1].italic, isTrue);
      final code = spans.firstWhere((s) => s.code);
      expect(code.text, '**x**');
      expect(spans.last.text, ' *lit* snake_case_name');
      expect(spans.last.italic, isFalse);
    });

    test('links: only http, https and mailto are kept', () {
      final spans = MarkdownParser.inline(
        '[site](https://feeddesk.app/x) [bad](javascript:alert(1)) '
        '[mail](mailto:a@b.co) [rel](/local)',
      );
      final linked = spans.where((s) => s.link != null).toList();
      expect(linked.map((s) => s.link.toString()), [
        'https://feeddesk.app/x',
        'mailto:a@b.co',
      ]);
      expect(spans.map((s) => s.text).join(), contains('bad'));
      expect(spans.map((s) => s.text).join(), isNot(contains('javascript')));
    });

    test('raw HTML is shown as text, not interpreted', () {
      final blocks = MarkdownParser.parse('<script>alert(1)</script> <b>x</b>');
      final text = (blocks.single as MdParagraph).spans
          .map((s) => s.text)
          .join();
      expect(text, '<script>alert(1)</script> <b>x</b>');
    });
  });

  testWidgets('FeedDeskMarkdown renders styles and tappable safe links', (
    tester,
  ) async {
    Uri? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedDeskMarkdown(
            '## Başlık\n\n**Kalın** ve [bağlantı](https://example.com)',
            onLinkTap: (uri) => tapped = uri,
          ),
        ),
      ),
    );
    expect(find.text('Başlık'), findsOneWidget);
    final paragraph = tester
        .widgetList<RichText>(find.byType(RichText))
        .firstWhere((w) => w.text.toPlainText().contains('Kalın'));
    final spans = <TextSpan>[];
    paragraph.text.visitChildren((span) {
      if (span is TextSpan && span.text != null) spans.add(span);
      return true;
    });
    expect(
      spans.firstWhere((s) => s.text == 'Kalın').style?.fontWeight,
      FontWeight.w700,
    );
    final link = spans.firstWhere((s) => s.text == 'bağlantı');
    (link.recognizer! as TapGestureRecognizer).onTap!();
    expect(tapped, Uri.parse('https://example.com'));
  });
}
