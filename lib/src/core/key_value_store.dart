import 'package:shared_preferences/shared_preferences.dart';

abstract interface class KeyValueStore {
  Future<String?> read(String key);

  Future<void> write(String key, String? value);
}

class SharedPreferencesStore implements KeyValueStore {
  SharedPreferencesStore({this.prefix = 'feeddesk.'});

  final String prefix;
  Future<SharedPreferences>? _prefs;

  Future<SharedPreferences> get _instance =>
      _prefs ??= SharedPreferences.getInstance();

  @override
  Future<String?> read(String key) async =>
      (await _instance).getString('$prefix$key');

  @override
  Future<void> write(String key, String? value) async {
    final prefs = await _instance;
    if (value == null) {
      await prefs.remove('$prefix$key');
    } else {
      await prefs.setString('$prefix$key', value);
    }
  }
}

class MemoryStore implements KeyValueStore {
  MemoryStore([Map<String, String>? initial]) : values = {...?initial};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
