class PiiMasker {
  const PiiMasker({this.enabled = true});

  static const redacted = '[redacted]';

  final bool enabled;

  static final _email = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
  );
  static final _card = RegExp(r'(?<![\d])(?:\d[ \-]?){12,18}\d(?![\d])');
  static final _phone = RegExp(r'(?<![\w.])\+?\(?\d[\d\s().\-]{6,}\d(?![\w])');
  static final _secretAssignment = RegExp(
    r'''((?:password|passwd|pwd)["']?\s*[:=]\s*["']?)([^\s"'&,;}]+)''',
    caseSensitive: false,
  );
  static final _secretKey = RegExp(
    r'pass(word|wd)?$|^pwd$',
    caseSensitive: false,
  );

  static bool isSensitiveKey(String key) => _secretKey.hasMatch(key);

  String maskText(String input) {
    if (!enabled || input.isEmpty) return input;
    var output = input.replaceAllMapped(
      _secretAssignment,
      (m) => '${m[1]}$redacted',
    );
    output = output.replaceAll(_email, redacted);
    output = maskCards(output, force: true);
    output = output.replaceAllMapped(_phone, (m) {
      final candidate = m[0]!;
      final digits = candidate.replaceAll(RegExp(r'\D'), '').length;
      if (digits < 9 || digits > 15) return candidate;
      if (RegExp(r'^[\d.]+$').hasMatch(candidate)) return candidate;
      if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(candidate)) return candidate;
      return redacted;
    });
    return output;
  }

  String maskCards(String input, {bool force = false}) {
    if ((!enabled && !force) || input.isEmpty) return input;
    return input.replaceAll(_card, redacted);
  }

  Object? maskValue(Object? value, {String? key}) {
    if (!enabled) return value;
    if (key != null && isSensitiveKey(key) && value != null) return redacted;
    if (value is String) return maskText(value);
    if (value is Map) {
      return value.map(
        (k, v) => MapEntry(k.toString(), maskValue(v, key: k.toString())),
      );
    }
    if (value is Iterable) return value.map((v) => maskValue(v)).toList();
    return value;
  }

  Map<String, Object?> maskMap(Map<String, Object?> map) =>
      (maskValue(map) as Map).cast<String, Object?>();

  static String maskUrlQuery(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    final cleaned = (uri.userInfo.isEmpty ? uri : uri.replace(userInfo: ''))
        .removeFragment()
        .toString();
    final index = cleaned.indexOf('?');
    if (index < 0) return cleaned;
    final masked = cleaned
        .substring(index + 1)
        .split('&')
        .where((p) => p.isNotEmpty)
        .map((p) {
          final eq = p.indexOf('=');
          return '${eq < 0 ? p : p.substring(0, eq)}=$redacted';
        })
        .join('&');
    return '${cleaned.substring(0, index)}?$masked';
  }
}
