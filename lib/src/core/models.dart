import 'dart:ui';

enum FeedbackType {
  bug('bug'),
  feature('feature'),
  general('general');

  const FeedbackType(this.wireName);

  final String wireName;
}

enum FeedDeskLogLevel {
  log('log'),
  info('info'),
  warn('warn'),
  error('error'),
  debug('debug');

  const FeedDeskLogLevel(this.wireName);

  final String wireName;
}

enum BreadcrumbType {
  navigation('navigation'),
  event('event'),
  log('log'),
  custom('custom');

  const BreadcrumbType(this.wireName);

  final String wireName;
}

enum FeedDeskThemeMode {
  light('light'),
  dark('dark'),
  auto('auto');

  const FeedDeskThemeMode(this.wireName);

  final String wireName;

  static FeedDeskThemeMode? fromWire(Object? value) {
    for (final mode in values) {
      if (mode.wireName == value) return mode;
    }
    return null;
  }
}

String isoNow(DateTime Function() clock) => clock().toUtc().toIso8601String();

class LogEntry {
  const LogEntry(this.level, this.message, this.timestamp);

  final FeedDeskLogLevel level;
  final String message;
  final String timestamp;

  Map<String, Object?> toJson() => {
    'level': level.wireName,
    'message': message,
    'timestamp': timestamp,
  };
}

class Breadcrumb {
  const Breadcrumb(this.type, this.message, this.timestamp, [this.data]);

  final BreadcrumbType type;
  final String message;
  final String timestamp;
  final Map<String, Object?>? data;

  Map<String, Object?> toJson() => {
    'type': type.wireName,
    'message': message,
    'timestamp': timestamp,
    'data': data ?? const <String, Object?>{},
  };
}

class NetworkEntry {
  const NetworkEntry({
    required this.method,
    required this.url,
    required this.status,
    required this.durationMs,
    required this.timestamp,
    this.error,
  });

  final String method;
  final String url;
  final int? status;
  final int durationMs;
  final String timestamp;
  final String? error;

  Map<String, Object?> toJson() => {
    'method': method,
    'url': url,
    'status': status ?? 0,
    'durationMs': durationMs,
    'timestamp': timestamp,
    if (error != null) 'error': error,
  };
}

class RemoteConfig {
  const RemoteConfig({
    this.projectId,
    this.projectName,
    this.brandColor,
    this.defaultLanguage,
    this.feedbackEnabled = true,
    this.chatEnabled = false,
    this.boardEnabled = false,
    this.changelogEnabled = false,
    this.roadmapEnabled = false,
    this.retentionEnabled = false,
    this.piiMasking = true,
    this.position = 'bottom-right',
    this.theme,
    this.showLauncher = true,
    this.shakeToOpen = true,
    this.appearance = FeedDeskAppearance.empty,
  });

  final String? projectId;
  final String? projectName;
  final Color? brandColor;
  final String? defaultLanguage;
  final bool feedbackEnabled;
  final bool chatEnabled;
  final bool boardEnabled;
  final bool changelogEnabled;
  final bool roadmapEnabled;
  final bool retentionEnabled;
  final bool piiMasking;
  final String position;
  final FeedDeskThemeMode? theme;
  final bool showLauncher;
  final bool shakeToOpen;
  final FeedDeskAppearance appearance;

  factory RemoteConfig.fromJson(Map<String, Object?> json) {
    Map<String, Object?> section(String name) {
      final value = json[name];
      return value is Map ? value.cast<String, Object?>() : const {};
    }

    final project = section('project');
    final features = section('features');
    final privacy = section('privacy');
    final widget = section('widget');
    bool flag(Map<String, Object?> map, String key, bool fallback) {
      final value = map[key];
      return value is bool ? value : fallback;
    }

    return RemoteConfig(
      projectId: project['id'] as String?,
      projectName: project['name'] as String?,
      brandColor: parseHexColor(project['brandColor']),
      defaultLanguage: project['defaultLanguage'] as String?,
      feedbackEnabled: flag(features, 'feedback', true),
      chatEnabled: flag(features, 'chat', false),
      boardEnabled: flag(features, 'board', false),
      changelogEnabled: flag(features, 'changelog', false),
      roadmapEnabled: flag(features, 'roadmap', flag(features, 'board', false)),
      retentionEnabled: flag(features, 'retention', false),
      piiMasking: flag(privacy, 'piiMasking', true),
      position: widget['position'] as String? ?? 'bottom-right',
      theme: FeedDeskThemeMode.fromWire(widget['theme']),
      showLauncher: flag(widget, 'showLauncher', true),
      shakeToOpen: flag(widget, 'shakeToOpen', true),
      appearance: FeedDeskAppearance.fromJson(widget['appearance']),
    );
  }
}

class FeedDeskPalette {
  const FeedDeskPalette({
    this.primary,
    this.onPrimary,
    this.accent,
    this.background,
    this.surface,
    this.text,
    this.mutedText,
    this.border,
  });

  static const empty = FeedDeskPalette();

  final Color? primary;
  final Color? onPrimary;
  final Color? accent;
  final Color? background;
  final Color? surface;
  final Color? text;
  final Color? mutedText;
  final Color? border;

  factory FeedDeskPalette.fromJson(Object? json) {
    if (json is! Map) return empty;
    Color? color(String key) => parseHexColor(json[key]);
    return FeedDeskPalette(
      primary: color('primary'),
      onPrimary: color('onPrimary'),
      accent: color('accent'),
      background: color('background'),
      surface: color('surface'),
      text: color('text'),
      mutedText: color('mutedText'),
      border: color('border'),
    );
  }

  List<Color?> get _values => [
    primary,
    onPrimary,
    accent,
    background,
    surface,
    text,
    mutedText,
    border,
  ];

  bool get isEmpty => _values.every((value) => value == null);

  @override
  bool operator ==(Object other) =>
      other is FeedDeskPalette && _listEquals(other._values, _values);

  @override
  int get hashCode => Object.hashAll(_values);
}

class FeedDeskAppearance {
  const FeedDeskAppearance({
    this.fontFamily,
    this.cornerRadius,
    this.light = FeedDeskPalette.empty,
    this.dark = FeedDeskPalette.empty,
  });

  static const empty = FeedDeskAppearance();
  static const defaultCornerRadius = 12;
  static const maxCornerRadius = 28;

  final String? fontFamily;
  final int? cornerRadius;
  final FeedDeskPalette light;
  final FeedDeskPalette dark;

  factory FeedDeskAppearance.fromJson(Object? json) {
    if (json is! Map) return empty;
    final font = json['fontFamily'];
    final radius = json['cornerRadius'];
    final colors = json['colors'];
    final palettes = colors is Map ? colors : const {};
    return FeedDeskAppearance(
      fontFamily: font is String && font.trim().isNotEmpty ? font.trim() : null,
      cornerRadius:
          radius is num &&
              radius.isFinite &&
              radius >= 0 &&
              radius <= maxCornerRadius
          ? radius.round()
          : null,
      light: FeedDeskPalette.fromJson(palettes['light']),
      dark: FeedDeskPalette.fromJson(palettes['dark']),
    );
  }

  FeedDeskPalette paletteFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  bool get isEmpty =>
      fontFamily == null &&
      cornerRadius == null &&
      light.isEmpty &&
      dark.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is FeedDeskAppearance &&
      other.fontFamily == fontFamily &&
      other.cornerRadius == cornerRadius &&
      other.light == light &&
      other.dark == dark;

  @override
  int get hashCode => Object.hash(fontFamily, cornerRadius, light, dark);
}

bool _listEquals(List<Object?> a, List<Object?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Color? parseHexColor(Object? value) {
  if (value is! String) return null;
  var hex = value.trim().replaceFirst('#', '');
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return null;
  final parsed = int.tryParse(hex, radix: 16);
  return parsed == null ? null : Color(parsed);
}
