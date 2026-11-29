import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/markdown/markdown_parser.dart';
import '../feeddesk_theme.dart';

class FeedDeskMarkdown extends StatefulWidget {
  const FeedDeskMarkdown(this.data, {super.key, this.onLinkTap});

  final String data;
  final ValueChanged<Uri>? onLinkTap;

  @override
  State<FeedDeskMarkdown> createState() => _FeedDeskMarkdownState();
}

class _FeedDeskMarkdownState extends State<FeedDeskMarkdown> {
  late List<MdBlock> _blocks;
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void initState() {
    super.initState();
    _blocks = MarkdownParser.parse(widget.data);
  }

  @override
  void didUpdateWidget(FeedDeskMarkdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _blocks = MarkdownParser.parse(widget.data);
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  TextSpan _spans(List<MdSpan> spans, TextStyle base) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return TextSpan(
      style: base,
      children: [for (final span in spans) _span(span, scheme)],
    );
  }

  InlineSpan _span(MdSpan span, ColorScheme scheme) {
    var style = TextStyle(
      fontWeight: span.bold ? FontWeight.w700 : null,
      fontStyle: span.italic ? FontStyle.italic : null,
    );
    if (span.code) {
      style = style.copyWith(
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Menlo', 'Courier'],
        backgroundColor: scheme.surfaceContainerHighest,
      );
    }
    final link = span.link;
    if (link == null) return TextSpan(text: span.text, style: style);
    final handler = widget.onLinkTap;
    TapGestureRecognizer? recognizer;
    if (handler != null) {
      recognizer = TapGestureRecognizer()..onTap = () => handler(link);
      _recognizers.add(recognizer);
    }
    return TextSpan(
      text: span.text,
      style: style.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
      ),
      recognizer: recognizer,
      semanticsLabel: span.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_recognizers.isNotEmpty) {
      final stale = List.of(_recognizers);
      _recognizers.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final recognizer in stale) {
          recognizer.dispose();
        }
      });
    }
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final body = text.bodyMedium ?? const TextStyle(fontSize: 14);
    final children = <Widget>[];
    for (final block in _blocks) {
      if (children.isNotEmpty) children.add(const SizedBox(height: 8));
      children.add(_block(block, body, text, theme.colorScheme));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _block(
    MdBlock block,
    TextStyle body,
    TextTheme text,
    ColorScheme scheme,
  ) {
    switch (block) {
      case MdHeading(:final level, :final spans):
        final style =
            switch (level) {
              1 => text.titleLarge,
              2 => text.titleMedium,
              _ => text.titleSmall,
            } ??
            body;
        return Semantics(
          header: true,
          child: Text.rich(
            _spans(spans, style.copyWith(fontWeight: FontWeight.w700)),
          ),
        );
      case MdParagraph(:final spans):
        return Text.rich(_spans(spans, body));
      case MdQuote(:final spans):
        return Container(
          padding: const EdgeInsetsDirectional.only(start: 12),
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: scheme.outlineVariant, width: 3),
            ),
          ),
          child: Text.rich(
            _spans(spans, body.copyWith(color: scheme.onSurfaceVariant)),
          ),
        );
      case MdList(:final ordered, :final items, :final start):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(ordered ? '${start + i}.' : '•', style: body),
                    ),
                    Expanded(child: Text.rich(_spans(items[i], body))),
                  ],
                ),
              ),
          ],
        );
      case MdCodeBlock(:final text):
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: FeedDeskShape.of(context).circular(8),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Text(
              text,
              textDirection: TextDirection.ltr,
              style: body.copyWith(
                fontFamily: 'monospace',
                fontFamilyFallback: const ['Menlo', 'Courier'],
              ),
            ),
          ),
        );
      case MdRule():
        return Divider(color: scheme.outlineVariant);
    }
  }
}
