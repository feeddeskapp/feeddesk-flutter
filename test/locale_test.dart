import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:feeddesk_flutter/src/i18n/locale_resolver.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('language mapping', () {
    final cases = {
      'no': 'nb',
      'nn-NO': 'nb',
      'nb_NO': 'nb',
      'iw': 'he',
      'iw-IL': 'he',
      'zh-TW': 'zh-Hant',
      'zh_HK': 'zh-Hant',
      'zh-Hant': 'zh-Hant',
      'zh-Hant-TW': 'zh-Hant',
      'zh': 'zh-Hans',
      'zh-CN': 'zh-Hans',
      'zh-Hans-CN': 'zh-Hans',
      'pt-BR': 'pt',
      'tr-TR': 'tr',
      'EN_us': 'en',
    };
    cases.forEach((input, expected) {
      test('$input -> $expected', () {
        expect(FeedDeskLocales.mapLanguage(input), expected);
      });
    });
  });

  group('fallback chain', () {
    test('requested -> mapped -> en -> tr', () {
      expect(FeedDeskLocales.candidates('pt-BR'), ['pt-BR', 'pt', 'en', 'tr']);
      expect(FeedDeskLocales.candidates('en'), ['en', 'tr']);
    });

    test('resolve picks the first available catalog', () {
      expect(FeedDeskLocales.resolve('de-DE', ['tr']), 'tr');
      expect(FeedDeskLocales.resolve('de-DE', ['tr', 'en']), 'en');
      expect(FeedDeskLocales.resolve('de-DE', ['tr', 'en', 'de']), 'de');
      expect(FeedDeskLocales.resolve('no', ['tr', 'nb']), 'nb');
      expect(
        FeedDeskLocales.resolve('zh-TW', ['tr', 'zh-Hans', 'zh-Hant']),
        'zh-Hant',
      );
    });

    test('strings fall back per key and interpolate params', () {
      final strings = FeedDeskStrings(
        'de-AT',
        catalog: {
          'tr': {'a': 'tr-a', 'b': 'tr-b', 'r': '{rating}/5'},
          'en': {'a': 'en-a'},
          'de': {'c': 'de-c'},
        },
      );
      expect(strings.locale, 'de');
      expect(strings.t('c'), 'de-c');
      expect(strings.t('a'), 'en-a');
      expect(strings.t('b'), 'tr-b');
      expect(strings.t('r', {'rating': 4}), '4/5');
      expect(strings.t('missing'), 'missing');
    });

    test('bundled catalog is used for the requested language', () {
      final japanese = FeedDeskStrings('ja-JP');
      expect(
        japanese.t('action.send'),
        isNot(FeedDeskStrings('tr').t('action.send')),
      );
      expect(japanese.t('action.send'), isNotEmpty);
    });

    test('unknown language falls back to English', () {
      expect(
        FeedDeskStrings('xx-YY').t('action.send'),
        FeedDeskStrings('en').t('action.send'),
      );
    });
  });

  group('RTL', () {
    test('ar, ur, he and iw are RTL', () {
      for (final code in ['ar', 'ar-EG', 'ur', 'he', 'iw']) {
        expect(FeedDeskLocales.isRtl(code), isTrue, reason: code);
        expect(FeedDeskLocales.directionOf(code), TextDirection.rtl);
      }
      expect(FeedDeskLocales.isRtl('tr'), isFalse);
    });

    test('strings direction follows the resolved catalog', () {
      final withArabic = FeedDeskStrings(
        'ar-SA',
        catalog: {
          'tr': {'k': 'v'},
          'ar': {'k': 'ع'},
        },
      );
      expect(withArabic.isRtl, isTrue);
    });
  });
}
