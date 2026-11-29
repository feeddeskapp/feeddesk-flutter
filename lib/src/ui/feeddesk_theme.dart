import 'package:flutter/material.dart';

import '../core/models.dart';
import '../feeddesk_client.dart';

class FeedDeskShape extends ThemeExtension<FeedDeskShape> {
  const FeedDeskShape({
    this.cornerRadius = FeedDeskAppearance.defaultCornerRadius,
  });

  static const standard = FeedDeskShape();

  final int cornerRadius;

  static FeedDeskShape of(BuildContext context) =>
      Theme.of(context).extension<FeedDeskShape>() ?? standard;

  double scale(double base) =>
      (base * cornerRadius / FeedDeskAppearance.defaultCornerRadius)
          .roundToDouble();

  Radius radius(double base) => Radius.circular(scale(base));

  BorderRadius circular(double base) => BorderRadius.circular(scale(base));

  @override
  FeedDeskShape copyWith({int? cornerRadius}) =>
      FeedDeskShape(cornerRadius: cornerRadius ?? this.cornerRadius);

  @override
  FeedDeskShape lerp(FeedDeskShape? other, double t) {
    if (other == null) return this;
    return FeedDeskShape(
      cornerRadius: (cornerRadius + (other.cornerRadius - cornerRadius) * t)
          .round(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FeedDeskShape && other.cornerRadius == cornerRadius;

  @override
  int get hashCode => cornerRadius.hashCode;
}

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

  static Color contrastOn(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
      ? Colors.white
      : Colors.black;

  static ThemeData forClient(FeedDeskClient client, Brightness brightness) =>
      build(
        client.brandColor,
        brightness,
        appearance: client.appearance,
        brandIsLocal: client.hasLocalBrandColor,
      );

  static Color launcherForeground(
    FeedDeskClient client,
    Brightness brightness,
  ) {
    final palette = client.appearance.paletteFor(brightness);
    if (palette.onPrimary != null) return palette.onPrimary!;
    if (!client.hasLocalBrandColor && palette.primary != null) {
      return contrastOn(palette.primary!);
    }
    return Colors.white;
  }

  static ThemeData build(
    Color brand,
    Brightness brightness, {
    FeedDeskAppearance appearance = FeedDeskAppearance.empty,
    bool brandIsLocal = false,
  }) {
    final scheme = _scheme(
      brand,
      brightness,
      appearance.paletteFor(brightness),
      brandIsLocal,
    );
    final shape = FeedDeskShape(
      cornerRadius:
          appearance.cornerRadius ?? FeedDeskAppearance.defaultCornerRadius,
    );
    final customRadius = appearance.cornerRadius != null;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: appearance.fontFamily,
    );
    return base.copyWith(
      extensions: [shape],
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: shape.circular(12)),
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: shape.circular(14)),
        ),
      ),
      dialogTheme: customRadius
          ? DialogThemeData(
              shape: RoundedRectangleBorder(borderRadius: shape.circular(28)),
            )
          : null,
      chipTheme: customRadius
          ? ChipThemeData(
              shape: RoundedRectangleBorder(borderRadius: shape.circular(8)),
            )
          : null,
    );
  }

  static ColorScheme _scheme(
    Color brand,
    Brightness brightness,
    FeedDeskPalette palette,
    bool brandIsLocal,
  ) {
    final primary = brandIsLocal ? null : palette.primary;
    final accent = palette.accent;
    final surface = palette.surface;
    final border = palette.border;
    return ColorScheme.fromSeed(
      seedColor: primary ?? brand,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    ).copyWith(
      tertiary: accent ?? FeedDeskOptions.coral,
      onTertiary: accent == null ? Colors.white : contrastOn(accent),
      primary: primary,
      onPrimary:
          palette.onPrimary ?? (primary == null ? null : contrastOn(primary)),
      surface: palette.background,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surface,
      surfaceContainerHighest: surface,
      onSurface: palette.text,
      onSurfaceVariant: palette.mutedText,
      outline: border,
      outlineVariant: border,
    );
  }
}
