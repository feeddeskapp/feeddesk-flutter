import 'package:flutter/widgets.dart';

class FeedDeskLocales {
  FeedDeskLocales._();

  static const supported = <String>[
    'tr',
    'en',
    'es',
    'pt',
    'fr',
    'id',
    'hi',
    'bn',
    'ur',
    'ar',
    'de',
    'it',
    'nl',
    'ca',
    'sv',
    'da',
    'nb',
    'fi',
    'pl',
    'cs',
    'sk',
    'hu',
    'ro',
    'hr',
    'el',
    'ru',
    'uk',
    'ms',
    'vi',
    'th',
    'ja',
    'ko',
    'zh-Hans',
    'zh-Hant',
    'he',
  ];

  static const rtl = <String>{'ar', 'ur', 'he'};

  static const fallbackChain = <String>['en', 'tr'];

  static String normalizeTag(String tag) => tag.trim().replaceAll('_', '-');

  static String mapLanguage(String tag) {
    final parts = normalizeTag(
      tag,
    ).split('-').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '';
    final language = parts.first.toLowerCase();
    final rest = parts.skip(1).map((p) => p.toLowerCase()).toSet();
    switch (language) {
      case 'no':
      case 'nn':
      case 'nb':
        return 'nb';
      case 'iw':
        return 'he';
      case 'in':
        return 'id';
      case 'zh':
        const traditional = {'hant', 'tw', 'hk', 'mo'};
        return rest.any(traditional.contains) ? 'zh-Hant' : 'zh-Hans';
      default:
        return language;
    }
  }

  static List<String> candidates(String requestedTag) {
    final normalized = normalizeTag(requestedTag);
    final result = <String>[];
    void add(String code) {
      if (code.isNotEmpty && !result.contains(code)) result.add(code);
    }

    add(normalized);
    add(mapLanguage(normalized));
    fallbackChain.forEach(add);
    return result;
  }

  static String resolve(String requestedTag, Iterable<String> available) {
    final availableSet = available.toSet();
    for (final candidate in candidates(requestedTag)) {
      if (availableSet.contains(candidate)) return candidate;
    }
    return 'tr';
  }

  static bool isRtl(String code) => rtl.contains(mapLanguage(code));

  static TextDirection directionOf(String code) =>
      isRtl(code) ? TextDirection.rtl : TextDirection.ltr;

  static String tagOf(Locale locale) => locale.toLanguageTag();
}
