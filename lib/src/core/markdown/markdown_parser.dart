class MdSpan {
  const MdSpan(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.code = false,
    this.link,
  });

  final String text;
  final bool bold;
  final bool italic;
  final bool code;
  final Uri? link;

  MdSpan _with(String text) =>
      MdSpan(text, bold: bold, italic: italic, code: code, link: link);

  bool _sameStyle(MdSpan other) =>
      bold == other.bold &&
      italic == other.italic &&
      code == other.code &&
      link == other.link;

  @override
  String toString() {
    final flags = [
      if (bold) 'b',
      if (italic) 'i',
      if (code) 'c',
      if (link != null) 'link=$link',
    ];
    return flags.isEmpty ? '"$text"' : '"$text"(${flags.join(',')})';
  }
}

sealed class MdBlock {
  const MdBlock();
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.spans);

  final int level;
  final List<MdSpan> spans;
}

class MdParagraph extends MdBlock {
  const MdParagraph(this.spans);

  final List<MdSpan> spans;
}

class MdQuote extends MdBlock {
  const MdQuote(this.spans);

  final List<MdSpan> spans;
}

class MdList extends MdBlock {
  const MdList({required this.ordered, required this.items, this.start = 1});

  final bool ordered;
  final int start;
  final List<List<MdSpan>> items;
}

class MdCodeBlock extends MdBlock {
  const MdCodeBlock(this.text);

  final String text;
}

class MdRule extends MdBlock {
  const MdRule();
}

class MarkdownParser {
  const MarkdownParser._();

  static const allowedSchemes = {'http', 'https', 'mailto'};
  static const maxLength = 20000;

  static final _heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$');
  static final _rule = RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$');
  static final _bullet = RegExp(r'^\s{0,3}[-*+]\s+(.*)$');
  static final _ordered = RegExp(r'^\s{0,3}(\d{1,9})[.)]\s+(.*)$');
  static final _quote = RegExp(r'^\s{0,3}>\s?(.*)$');
  static final _fence = RegExp(r'^\s{0,3}(```|~~~)');

  static List<MdBlock> parse(String source) {
    final text = source.length > maxLength
        ? source.substring(0, maxLength)
        : source;
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    final blocks = <MdBlock>[];
    final paragraph = <String>[];

    void flushParagraph() {
      if (paragraph.isEmpty) return;
      blocks.add(MdParagraph(inline(_joinLines(paragraph))));
      paragraph.clear();
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final fence = _fence.firstMatch(line);
      if (fence != null) {
        flushParagraph();
        final marker = fence.group(1)!;
        final code = <String>[];
        i++;
        while (i < lines.length && !lines[i].trimLeft().startsWith(marker)) {
          code.add(lines[i]);
          i++;
        }
        i++;
        blocks.add(MdCodeBlock(code.join('\n')));
        continue;
      }
      if (line.trim().isEmpty) {
        flushParagraph();
        i++;
        continue;
      }
      final heading = _heading.firstMatch(line);
      if (heading != null) {
        flushParagraph();
        blocks.add(
          MdHeading(heading.group(1)!.length, inline(heading.group(2)!)),
        );
        i++;
        continue;
      }
      if (_rule.hasMatch(line)) {
        flushParagraph();
        blocks.add(const MdRule());
        i++;
        continue;
      }
      if (_quote.hasMatch(line)) {
        flushParagraph();
        final quoted = <String>[];
        while (i < lines.length) {
          final match = _quote.firstMatch(lines[i]);
          if (match == null) break;
          quoted.add(match.group(1)!);
          i++;
        }
        blocks.add(MdQuote(inline(_joinLines(quoted))));
        continue;
      }
      final bullet = _bullet.firstMatch(line);
      final ordered = _ordered.firstMatch(line);
      if (bullet != null || ordered != null) {
        flushParagraph();
        final isOrdered = bullet == null;
        final start = isOrdered ? int.tryParse(ordered!.group(1)!) ?? 1 : 1;
        final items = <List<String>>[];
        while (i < lines.length) {
          final current = lines[i];
          final b = _bullet.firstMatch(current);
          final o = _ordered.firstMatch(current);
          if (isOrdered ? o != null : b != null) {
            items.add([isOrdered ? o!.group(2)! : b!.group(1)!]);
            i++;
            continue;
          }
          if (current.trim().isNotEmpty &&
              items.isNotEmpty &&
              current.startsWith(RegExp(r'\s{2,}')) &&
              b == null &&
              o == null) {
            items.last.add(current.trim());
            i++;
            continue;
          }
          break;
        }
        blocks.add(
          MdList(
            ordered: isOrdered,
            start: start,
            items: [for (final item in items) inline(_joinLines(item))],
          ),
        );
        continue;
      }
      paragraph.add(line);
      i++;
    }
    flushParagraph();
    return blocks;
  }

  static String _joinLines(List<String> lines) {
    final buffer = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final hardBreak = line.endsWith('  ') || line.endsWith(r'\');
      var content = line.trim();
      if (content.endsWith(r'\')) {
        content = content.substring(0, content.length - 1);
      }
      buffer.write(content);
      if (i < lines.length - 1) buffer.write(hardBreak ? '\n' : ' ');
    }
    return buffer.toString();
  }

  static Uri? safeLink(String raw) {
    final trimmed = raw.trim().split(RegExp(r'\s+')).first;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !allowedSchemes.contains(uri.scheme.toLowerCase())) {
      return null;
    }
    if (uri.scheme != 'mailto' && uri.host.isEmpty) return null;
    return uri;
  }

  static List<MdSpan> inline(String text) {
    final spans = <MdSpan>[];
    _inline(text, const MdSpan(''), spans);
    return _compact(spans);
  }

  static const _escapable = r'\`*_{}[]()#+-.!>~|';

  static void _inline(String text, MdSpan style, List<MdSpan> out) {
    final buffer = StringBuffer();
    void flush() {
      if (buffer.isNotEmpty) {
        out.add(style._with(buffer.toString()));
        buffer.clear();
      }
    }

    var i = 0;
    while (i < text.length) {
      final char = text[i];
      if (char == r'\' &&
          i + 1 < text.length &&
          _escapable.contains(text[i + 1])) {
        buffer.write(text[i + 1]);
        i += 2;
        continue;
      }
      if (char == '`') {
        final end = text.indexOf('`', i + 1);
        if (end > i + 1) {
          flush();
          out.add(
            MdSpan(
              text.substring(i + 1, end),
              bold: style.bold,
              italic: style.italic,
              code: true,
              link: style.link,
            ),
          );
          i = end + 1;
          continue;
        }
      }
      if (char == '[' && style.link == null) {
        final link = _matchLink(text, i);
        if (link != null) {
          flush();
          final uri = safeLink(link.url);
          final inner = MdSpan(
            '',
            bold: style.bold,
            italic: style.italic,
            code: style.code,
            link: uri,
          );
          _inline(link.label, inner, out);
          i = link.end;
          continue;
        }
      }
      if (char == '*' || char == '_') {
        final double = i + 1 < text.length && text[i + 1] == char;
        final delimiter = double ? '$char$char' : char;
        if (_canOpen(text, i, delimiter)) {
          final end = _findClose(text, i + delimiter.length, delimiter);
          if (end != null) {
            flush();
            final inner = MdSpan(
              '',
              bold: style.bold || double,
              italic: style.italic || !double,
              code: style.code,
              link: style.link,
            );
            _inline(text.substring(i + delimiter.length, end), inner, out);
            i = end + delimiter.length;
            continue;
          }
        }
      }
      buffer.write(char);
      i++;
    }
    flush();
  }

  static bool _isWord(String char) =>
      RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(char);

  static bool _canOpen(String text, int index, String delimiter) {
    final after = index + delimiter.length;
    if (after >= text.length || text[after].trim().isEmpty) return false;
    if (delimiter.startsWith('_') && index > 0 && _isWord(text[index - 1])) {
      return false;
    }
    return true;
  }

  static int? _findClose(String text, int from, String delimiter) {
    var i = from;
    while (i < text.length) {
      if (text[i] == r'\') {
        i += 2;
        continue;
      }
      if (text[i] == '`') {
        final end = text.indexOf('`', i + 1);
        if (end > i) {
          i = end + 1;
          continue;
        }
      }
      final pair = '$delimiter$delimiter';
      if (delimiter.length == 1 && text.startsWith(pair, i)) {
        final close = text.indexOf(pair, i + 2);
        i = close < 0 ? i + 2 : close + 2;
        continue;
      }
      if (text.startsWith(delimiter, i) &&
          i > from &&
          text[i - 1].trim().isNotEmpty) {
        final after = i + delimiter.length;
        if (delimiter.startsWith('_') &&
            after < text.length &&
            _isWord(text[after])) {
          i++;
          continue;
        }
        return i;
      }
      i++;
    }
    return null;
  }

  static ({String label, String url, int end})? _matchLink(
    String text,
    int start,
  ) {
    var depth = 0;
    var close = -1;
    for (var i = start; i < text.length; i++) {
      if (text[i] == r'\') {
        i++;
        continue;
      }
      if (text[i] == '[') depth++;
      if (text[i] == ']') {
        depth--;
        if (depth == 0) {
          close = i;
          break;
        }
      }
    }
    if (close < 0 || close + 1 >= text.length || text[close + 1] != '(') {
      return null;
    }
    final end = text.indexOf(')', close + 2);
    if (end < 0) return null;
    return (
      label: text.substring(start + 1, close),
      url: text.substring(close + 2, end),
      end: end + 1,
    );
  }

  static List<MdSpan> _compact(List<MdSpan> spans) {
    final result = <MdSpan>[];
    for (final span in spans) {
      if (span.text.isEmpty) continue;
      if (result.isNotEmpty && result.last._sameStyle(span)) {
        result[result.length - 1] = span._with(result.last.text + span.text);
      } else {
        result.add(span);
      }
    }
    return result;
  }
}
