import 'locale_resolver.dart';
import 'strings.g.dart';

class FeedDeskStrings {
  FeedDeskStrings(
    this.requestedTag, {
    Map<String, Map<String, String>> catalog = feedDeskStrings,
  }) : _chain = FeedDeskLocales.candidates(
         requestedTag,
       ).where(catalog.containsKey).map((code) => catalog[code]!).toList(),
       locale = FeedDeskLocales.resolve(requestedTag, catalog.keys);

  final String requestedTag;
  final String locale;
  final List<Map<String, String>> _chain;

  bool get isRtl => FeedDeskLocales.isRtl(locale);

  String t(String key, [Map<String, Object?> params = const {}]) {
    String? value;
    for (final table in _chain) {
      value = table[key];
      if (value != null) break;
    }
    var result = value ?? key;
    params.forEach((name, param) {
      result = result.replaceAll('{$name}', '$param');
    });
    return result;
  }
}
