import 'package:flutter/material.dart';

import '../core/models.dart';
import '../feeddesk_client.dart';

class FeedDeskThemeBuilder {
  const FeedDeskThemeBuilder._();

  static Brightness brightnessFor(
    FeedDeskThemeMode mode,
    Brightness platform,
  ) => switch (mode) {
    FeedDeskThemeMode.light => Brightness.light,
    FeedDeskThemeMode.dark => Brightness.dark,
    FeedDeskThemeMode.auto => platform,
  };

  static ThemeData build(Color brand, Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: brand,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    ).copyWith(tertiary: FeedDeskOptions.coral, onTertiary: Colors.white);
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
    );
    return base.copyWith(
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}
