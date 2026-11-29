import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/models.dart';
import 'package:feeddesk_flutter/src/ui/feeddesk_theme.dart';
import 'package:feeddesk_flutter/src/ui/screenshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

RemoteConfig config({Object? appearance, String? brandColor = '#14213D'}) =>
    RemoteConfig.fromJson({
      'project': {'id': 'p1', 'brandColor': brandColor},
      'features': {'feedback': true},
      'widget': {
        'theme': 'auto',
        'showLauncher': false,
        'appearance': ?appearance,
      },
    });

FeedDeskClient makeClient({Color? brandColor}) => FeedDeskClient(
  FeedDeskOptions(key: 'pk_test', captureErrors: false, brandColor: brandColor),
  httpClient: FakeBackend((_, _) => FakeBackend.json(404, {})).client,
  store: MemoryStore(),
  deviceContext: FakeDeviceContext(),
  accelerationSource: () => const Stream<List<double>>.empty(),
  deviceLocale: () => 'en-US',
);

void main() {
  group('FeedDeskAppearance.fromJson', () {
    test('missing appearance is empty', () {
      expect(config().appearance, FeedDeskAppearance.empty);
      expect(config().appearance.isEmpty, isTrue);
    });

    test('invalid values are ignored', () {
      final appearance = FeedDeskAppearance.fromJson({
        'fontFamily': '  ',
        'cornerRadius': 40,
        'colors': {
          'light': {'primary': 'red', 'text': 42},
          'dark': 'nope',
        },
      });
      expect(appearance, FeedDeskAppearance.empty);
      expect(FeedDeskAppearance.fromJson('x'), FeedDeskAppearance.empty);
      expect(
        FeedDeskAppearance.fromJson({'cornerRadius': -1}).cornerRadius,
        isNull,
      );
    });

    test('partial values are parsed', () {
      final appearance = FeedDeskAppearance.fromJson({
        'fontFamily': 'Inter',
        'cornerRadius': 0,
        'colors': {
          'light': {'primary': '#FF0000', 'border': '#cccccc'},
        },
      });
      expect(appearance.fontFamily, 'Inter');
      expect(appearance.cornerRadius, 0);
      expect(appearance.light.primary, const Color(0xFFFF0000));
      expect(appearance.light.border, const Color(0xFFCCCCCC));
      expect(appearance.light.text, isNull);
      expect(appearance.dark.isEmpty, isTrue);
      expect(appearance.paletteFor(Brightness.light), appearance.light);
      expect(appearance.paletteFor(Brightness.dark), appearance.dark);
    });

    test('equality', () {
      Map<String, Object?> json() => {
        'fontFamily': 'Inter',
        'cornerRadius': 20,
        'colors': {
          'dark': {'surface': '#101010'},
        },
      };
      expect(
        FeedDeskAppearance.fromJson(json()),
        FeedDeskAppearance.fromJson(json()),
      );
      expect(
        FeedDeskAppearance.fromJson(json()).hashCode,
        FeedDeskAppearance.fromJson(json()).hashCode,
      );
      expect(
        FeedDeskAppearance.fromJson(json()),
        isNot(FeedDeskAppearance.fromJson({'cornerRadius': 20})),
      );
    });
  });

  group('primary color precedence', () {
    const palettePrimary = Color(0xFF00AA55);
    final appearance = {
      'colors': {
        'light': {'primary': '#00AA55'},
      },
    };

    test('palette primary beats project brand', () {
      final client = makeClient();
      addTearDown(client.dispose);
      client.session.config.value = config(appearance: appearance);
      expect(client.brandColorFor(Brightness.light), palettePrimary);
      expect(client.brandColorFor(Brightness.dark), const Color(0xFF14213D));
      final scheme = FeedDeskThemeBuilder.forClient(
        client,
        Brightness.light,
      ).colorScheme;
      expect(scheme.primary, palettePrimary);
      expect(scheme.onPrimary, FeedDeskThemeBuilder.contrastOn(palettePrimary));
    });

    test('local brand color beats palette primary', () {
      const local = Color(0xFF6633CC);
      final client = makeClient(brandColor: local);
      addTearDown(client.dispose);
      client.session.config.value = config(appearance: appearance);
      expect(client.brandColorFor(Brightness.light), local);
      final scheme = FeedDeskThemeBuilder.forClient(
        client,
        Brightness.light,
      ).colorScheme;
      expect(
        scheme.primary,
        FeedDeskThemeBuilder.build(local, Brightness.light).colorScheme.primary,
      );
      expect(
        FeedDeskThemeBuilder.launcherForeground(client, Brightness.light),
        Colors.white,
      );
    });

    test('project brand and default fallback', () {
      final client = makeClient();
      addTearDown(client.dispose);
      expect(client.brandColorFor(Brightness.light), FeedDeskOptions.navy);
      client.session.config.value = config(brandColor: '#123456');
      expect(client.brandColorFor(Brightness.light), const Color(0xFF123456));
    });
  });

  group('palette', () {
    test('maps keys onto the color scheme', () {
      final theme = FeedDeskThemeBuilder.build(
        FeedDeskOptions.navy,
        Brightness.dark,
        appearance: FeedDeskAppearance.fromJson({
          'colors': {
            'dark': {
              'onPrimary': '#111111',
              'accent': '#FFD000',
              'background': '#000000',
              'surface': '#202020',
              'text': '#FAFAFA',
              'mutedText': '#A0A0A0',
              'border': '#333333',
            },
          },
        }),
      );
      final scheme = theme.colorScheme;
      expect(scheme.onPrimary, const Color(0xFF111111));
      expect(scheme.tertiary, const Color(0xFFFFD000));
      expect(scheme.onTertiary, Colors.black);
      expect(scheme.surface, const Color(0xFF000000));
      expect(scheme.surfaceContainerLow, const Color(0xFF202020));
      expect(scheme.surfaceContainerHigh, const Color(0xFF202020));
      expect(scheme.surfaceContainerHighest, const Color(0xFF202020));
      expect(scheme.onSurface, const Color(0xFFFAFAFA));
      expect(scheme.onSurfaceVariant, const Color(0xFFA0A0A0));
      expect(scheme.outline, const Color(0xFF333333));
      expect(scheme.outlineVariant, const Color(0xFF333333));
      expect(theme.textTheme.bodyMedium?.color, const Color(0xFFFAFAFA));
    });

    test('empty appearance builds the current theme', () {
      for (final brightness in Brightness.values) {
        final plain = FeedDeskThemeBuilder.build(
          FeedDeskOptions.navy,
          brightness,
        );
        final empty = FeedDeskThemeBuilder.build(
          FeedDeskOptions.navy,
          brightness,
          appearance: FeedDeskAppearance.fromJson({
            'fontFamily': null,
            'cornerRadius': null,
            'colors': {'light': {}, 'dark': {}},
          }),
        );
        expect(empty.colorScheme, plain.colorScheme);
        expect(empty.colorScheme.tertiary, FeedDeskOptions.coral);
        expect(empty.colorScheme.onTertiary, Colors.white);
        expect(empty.textTheme, plain.textTheme);
        expect(empty.chipTheme, plain.chipTheme);
        expect(empty.dialogTheme, plain.dialogTheme);
        expect(
          (empty.inputDecorationTheme.border as OutlineInputBorder)
              .borderRadius,
          BorderRadius.circular(12),
        );
        expect(
          empty.filledButtonTheme.style?.shape?.resolve({}),
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        );
        expect(empty.extension<FeedDeskShape>(), FeedDeskShape.standard);
      }
    });

    test('font family applies to text styles', () {
      final theme = FeedDeskThemeBuilder.build(
        FeedDeskOptions.navy,
        Brightness.light,
        appearance: const FeedDeskAppearance(fontFamily: 'Inter'),
      );
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
      expect(theme.textTheme.titleLarge?.fontFamily, 'Inter');
    });
  });

  group('corner radius', () {
    test('scales radii proportionally', () {
      expect(FeedDeskShape.standard.scale(16), 16);
      expect(const FeedDeskShape(cornerRadius: 0).scale(16), 0);
      expect(const FeedDeskShape(cornerRadius: 24).scale(16), 32);
      expect(const FeedDeskShape(cornerRadius: 6).scale(10), 5);
      expect(const FeedDeskShape(cornerRadius: 8).scale(14), 9);
      expect(
        const FeedDeskShape(cornerRadius: 28).circular(12),
        BorderRadius.circular(28),
      );
    });

    test('theme carries the scaled component shapes', () {
      final theme = FeedDeskThemeBuilder.build(
        FeedDeskOptions.navy,
        Brightness.light,
        appearance: const FeedDeskAppearance(cornerRadius: 0),
      );
      expect(theme.extension<FeedDeskShape>()?.cornerRadius, 0);
      expect(
        (theme.inputDecorationTheme.border as OutlineInputBorder).borderRadius,
        BorderRadius.zero,
      );
      expect(
        theme.filledButtonTheme.style?.shape?.resolve({}),
        const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      );
      expect(
        theme.chipTheme.shape,
        const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      );
    });

    testWidgets('panel picks up remote appearance and refreshes', (
      tester,
    ) async {
      final client = makeClient();
      addTearDown(client.dispose);
      client.session.config.value = config();
      await tester.pumpWidget(
        FeedDeskScope(
          client: client,
          showLauncher: false,
          screenshotCapture: (_) async => const ScreenshotState.failed(),
          child: const MaterialApp(home: Scaffold(body: Text('Host'))),
        ),
      );
      client.show();
      await tester.pumpAndSettle();
      final title = find.text(client.strings.t('home.title'));
      expect(title, findsOneWidget);
      expect(FeedDeskShape.of(tester.element(title)).cornerRadius, 12);

      client.session.config.value = config(
        appearance: {
          'fontFamily': 'Inter',
          'cornerRadius': 24,
          'colors': {
            'light': {'background': '#FAF7F0'},
          },
        },
      );
      await tester.pumpAndSettle();
      final theme = Theme.of(tester.element(title));
      expect(FeedDeskShape.of(tester.element(title)).cornerRadius, 24);
      expect(theme.colorScheme.surface, const Color(0xFFFAF7F0));
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Inter');
    });
  });
}
