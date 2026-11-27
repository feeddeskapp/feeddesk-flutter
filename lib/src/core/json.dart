import 'dart:convert';

Map<String, Object?> asMap(Object? value) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) return value.map((k, v) => MapEntry('$k', v));
  return const {};
}

Map<String, Object?>? asMapOrNull(Object? value) =>
    value is Map ? asMap(value) : null;

List<Map<String, Object?>> asMapList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map(asMap).toList();
}

String? asString(Object? value) => value is String ? value : null;

int asInt(Object? value, [int fallback = 0]) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? fallback;

int? asIntOrNull(Object? value) => value is num
    ? value.toInt()
    : (value is String ? int.tryParse(value) : null);

bool asBool(Object? value, [bool fallback = false]) =>
    value is bool ? value : fallback;

DateTime? asDate(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

Map<String, Object?>? decodeJsonObject(Object? value) {
  if (value is Map) return asMap(value);
  if (value is String && value.trim().startsWith('{')) {
    try {
      return asMapOrNull(jsonDecode(value));
    } on FormatException {
      return null;
    }
  }
  return null;
}
