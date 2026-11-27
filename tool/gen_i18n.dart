import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final packageRoot = File.fromUri(Platform.script).parent.parent;
  final monorepoDir = Directory('${packageRoot.path}/../shared/i18n');
  final sourceDir = Directory(
    args.isNotEmpty
        ? args.first
        : monorepoDir.existsSync()
        ? monorepoDir.path
        : '${packageRoot.path}/i18n',
  );
  final outFile = File('${packageRoot.path}/lib/src/i18n/strings.g.dart');

  if (!sourceDir.existsSync()) {
    stderr.writeln('i18n source directory not found: ${sourceDir.path}');
    exit(1);
  }

  final files =
      sourceDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => _code(a).compareTo(_code(b)));

  final locales = <String, Map<String, String>>{};
  for (final file in files) {
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map) {
      stderr.writeln('Skipping ${file.path}: root is not an object');
      continue;
    }
    final entries = <String, String>{};
    final keys = decoded.keys.map((k) => k.toString()).toList()..sort();
    for (final key in keys) {
      final value = decoded[key];
      if (value is String) entries[key] = value;
    }
    locales[_code(file)] = entries;
  }

  if (!locales.containsKey('tr')) {
    stderr.writeln('Source locale tr.json is missing');
    exit(1);
  }

  final buffer = StringBuffer()
    ..writeln('const Map<String, Map<String, String>> feedDeskStrings = {');
  locales.forEach((code, entries) {
    buffer.writeln('  ${_literal(code)}: {');
    entries.forEach((key, value) {
      buffer.writeln('    ${_literal(key)}: ${_literal(value)},');
    });
    buffer.writeln('  },');
  });
  buffer.writeln('};');

  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(buffer.toString());
  stdout.writeln(
    'Wrote ${outFile.path} (${locales.length} locale(s): ${locales.keys.join(', ')})',
  );
}

String _code(File file) {
  final name = file.uri.pathSegments.last;
  return name.substring(0, name.length - '.json'.length);
}

String _literal(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return "'$escaped'";
}
