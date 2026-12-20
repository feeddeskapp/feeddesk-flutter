import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'api_client.dart';
import 'key_value_store.dart';
import 'models.dart';

class IdentityEnvironment {
  const IdentityEnvironment({
    required this.locale,
    required this.timezone,
    required this.platform,
    this.country,
    this.appVersion,
  });

  final String locale;
  final String timezone;
  final String platform;
  final String? country;
  final String? appVersion;
}

class UserIdentity {
  const UserIdentity({
    this.userId,
    this.email,
    this.name,
    this.traits = const {},
    this.revenueCatAppUserId,
    this.adaptyProfileId,
    this.marketingOptIn,
  });

  final String? userId;
  final String? email;
  final String? name;
  final Map<String, Object?> traits;
  final String? revenueCatAppUserId;
  final String? adaptyProfileId;
  final bool? marketingOptIn;

  static const maxTraits = 50;

  UserIdentity copyWith({bool? marketingOptIn, String? revenueCatAppUserId}) =>
      UserIdentity(
        userId: userId,
        email: email,
        name: name,
        traits: traits,
        revenueCatAppUserId: revenueCatAppUserId ?? this.revenueCatAppUserId,
        adaptyProfileId: adaptyProfileId,
        marketingOptIn: marketingOptIn ?? this.marketingOptIn,
      );

  Map<String, Object?> toJson() => {
    if (userId != null) 'userId': userId,
    if (email != null) 'email': email,
    if (name != null) 'name': name,
    if (traits.isNotEmpty) 'traits': traits,
    if (revenueCatAppUserId != null) 'revenueCatAppUserId': revenueCatAppUserId,
    if (adaptyProfileId != null) 'adaptyProfileId': adaptyProfileId,
    if (marketingOptIn != null) 'marketingOptIn': marketingOptIn,
  };

  factory UserIdentity.fromJson(Map<String, Object?> json) {
    final traits = json['traits'];
    return UserIdentity(
      userId: json['userId'] as String?,
      email: json['email'] as String?,
      name: json['name'] as String?,
      traits: traits is Map ? traits.cast<String, Object?>() : const {},
      revenueCatAppUserId: json['revenueCatAppUserId'] as String?,
      adaptyProfileId: json['adaptyProfileId'] as String?,
      marketingOptIn: json['marketingOptIn'] as bool?,
    );
  }

  static Map<String, Object?> limitTraits(Map<String, Object?>? traits) {
    if (traits == null || traits.isEmpty) return const {};
    return Map.fromEntries(traits.entries.take(maxTraits));
  }
}

class SessionManager {
  SessionManager({
    required this.api,
    required this.store,
    required this.environment,
    required this.scope,
    DateTime Function()? clock,
    String Function()? idGenerator,
  }) : _clock = clock ?? DateTime.now,
       _idGenerator = idGenerator ?? (() => const Uuid().v4());

  static const _kAnonymousId = 'anonymousId';
  static const _kSession = 'session';
  static const _kConfig = 'config';
  static const _kIdentity = 'identity';

  final FeedDeskApiClient api;
  final KeyValueStore store;
  final Future<IdentityEnvironment> Function() environment;
  final String scope;
  final DateTime Function() _clock;
  final String Function() _idGenerator;

  final ValueNotifier<RemoteConfig?> config = ValueNotifier<RemoteConfig?>(
    null,
  );

  Future<void>? _loading;
  String? _anonymousId;
  UserIdentity _identity = const UserIdentity();
  String? _token;
  DateTime? _expiresAt;
  String? _fingerprint;
  String? endUserId;
  Future<String>? _inFlight;
  bool _loaded = false;

  String? get anonymousId => _anonymousId;

  UserIdentity get identity => _identity;

  bool get hasValidToken =>
      _token != null &&
      (_expiresAt == null ||
          _expiresAt!.isAfter(_clock().add(const Duration(minutes: 1))));

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      _anonymousId = await store.read(_kAnonymousId);
      if (_anonymousId == null || _anonymousId!.isEmpty) {
        _anonymousId = _idGenerator();
        await store.write(_kAnonymousId, _anonymousId);
      }
      final identityJson = _decode(await store.read(_kIdentity));
      if (identityJson != null && !_identityTouched) {
        _identity = UserIdentity.fromJson(identityJson);
      }
      final sessionJson = _decode(await store.read(_kSession));
      if (sessionJson != null && sessionJson['scope'] == scope) {
        _token = sessionJson['token'] as String?;
        _expiresAt = DateTime.tryParse(
          sessionJson['expiresAt'] as String? ?? '',
        );
        _fingerprint = sessionJson['fingerprint'] as String?;
        endUserId = sessionJson['endUserId'] as String?;
      }
      final configJson = _decode(await store.read(_kConfig));
      if (configJson != null && config.value == null) {
        config.value = RemoteConfig.fromJson(configJson);
      }
    } catch (_) {
      _anonymousId ??= _idGenerator();
    }
    _loaded = true;
  }

  bool _identityTouched = false;

  void updateIdentity(UserIdentity identity) {
    _identityTouched = true;
    _identity = identity;
    unawaited(_persistIdentity());
  }

  Future<void> reset() async {
    await load();
    _identityTouched = true;
    _identity = const UserIdentity();
    _token = null;
    _expiresAt = null;
    _fingerprint = null;
    endUserId = null;
    _anonymousId = _idGenerator();
    await store.write(_kAnonymousId, _anonymousId);
    await store.write(_kSession, null);
    await store.write(_kIdentity, null);
  }

  Future<void> _persistIdentity() async {
    try {
      await load();
      await store.write(_kIdentity, jsonEncode(_identity.toJson()));
    } catch (_) {}
  }

  Future<Map<String, Object?>> _identifyBody() async {
    final env = await environment();
    return {
      'anonymousId': _anonymousId,
      ..._identity.toJson(),
      'locale': env.locale,
      'timezone': env.timezone,
      'platform': env.platform,
      if (env.country != null) 'country': env.country,
      if (env.appVersion != null) 'appVersion': env.appVersion,
    };
  }

  Future<String> token() async {
    await load();
    final body = await _identifyBody();
    final fingerprint = jsonEncode(body);
    if (hasValidToken && fingerprint == _fingerprint) return _token!;
    return _inFlight ??= _identify(body, fingerprint).whenComplete(() {
      _inFlight = null;
    });
  }

  Future<String> _identify(
    Map<String, Object?> body,
    String fingerprint,
  ) async {
    final result = await api.identify(body);
    _token = result.token;
    _expiresAt = result.expiresAt;
    _fingerprint = fingerprint;
    endUserId = result.endUserId;
    if (result.config.isNotEmpty) {
      config.value = RemoteConfig.fromJson(result.config);
      unawaited(_safeWrite(_kConfig, jsonEncode(result.config)));
    }
    unawaited(
      _safeWrite(
        _kSession,
        jsonEncode({
          'scope': scope,
          'token': _token,
          'expiresAt': _expiresAt?.toIso8601String(),
          'fingerprint': _fingerprint,
          'endUserId': endUserId,
        }),
      ),
    );
    return result.token;
  }

  void invalidateToken() {
    _token = null;
    _expiresAt = null;
  }

  Future<T> authorized<T>(Future<T> Function(String token) call) async {
    final current = await token();
    try {
      return await call(current);
    } on FeedDeskApiException catch (e) {
      if (!e.isSessionExpired) rethrow;
      invalidateToken();
      final renewed = await token();
      return call(renewed);
    }
  }

  void identifyInBackground() {
    unawaited(token().then((_) {}, onError: (Object _) {}));
  }

  bool get isLoaded => _loaded;

  Future<void> _safeWrite(String key, String? value) async {
    try {
      await store.write(key, value);
    } catch (_) {}
  }

  static Map<String, Object?>? _decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? decoded.cast<String, Object?>() : null;
    } on FormatException {
      return null;
    }
  }
}
