import '../api_client.dart';
import '../json.dart';
import '../session.dart';
import 'inbox_models.dart';

enum FeedDeskPushPlatform {
  ios('ios'),
  android('android'),
  web('web');

  const FeedDeskPushPlatform(this.wireName);

  final String wireName;
}

enum FeedDeskPushProvider {
  apns('apns'),
  fcm('fcm');

  const FeedDeskPushProvider(this.wireName);

  final String wireName;

  static FeedDeskPushProvider defaultFor(FeedDeskPushPlatform platform) =>
      platform == FeedDeskPushPlatform.ios
      ? FeedDeskPushProvider.apns
      : FeedDeskPushProvider.fcm;
}

class PushRegistration {
  const PushRegistration({
    required this.token,
    required this.platform,
    required this.provider,
    this.sandbox,
  });

  final String token;
  final FeedDeskPushPlatform platform;
  final FeedDeskPushProvider provider;
  final bool? sandbox;

  Map<String, Object?> toJson({String? locale, String? timezone}) => {
    'token': token,
    'platform': platform.wireName,
    'provider': provider.wireName,
    if (sandbox != null) 'sandbox': sandbox,
    'locale': ?locale,
    'timezone': ?timezone,
  };
}

abstract interface class EngagementApi {
  Future<void> registerPushToken(
    PushRegistration registration, {
    String? locale,
    String? timezone,
  });

  Future<void> removePushToken(String token);

  Future<bool> setMarketingOptIn(bool optIn);

  Future<bool?> marketingOptIn();

  Future<List<InboxItem>> inbox();

  Future<void> markSeen(List<String> ids);
}

class RestEngagementApi implements EngagementApi {
  RestEngagementApi({required this.api, required this.session});

  final FeedDeskApiClient api;
  final SessionManager session;

  Future<Map<String, Object?>> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) => session.authorized(
    (token) => api.request(method, path, token: token, body: body),
  );

  @override
  Future<void> registerPushToken(
    PushRegistration registration, {
    String? locale,
    String? timezone,
  }) async {
    await _call(
      'POST',
      '/push-token',
      body: registration.toJson(locale: locale, timezone: timezone),
    );
  }

  @override
  Future<void> removePushToken(String token) async {
    await _call('DELETE', '/push-token', body: {'token': token});
  }

  @override
  Future<bool> setMarketingOptIn(bool optIn) async {
    final json = await _call(
      'PATCH',
      '/preferences',
      body: {'marketingOptIn': optIn},
    );
    return asBool(json['marketingOptIn'], optIn);
  }

  @override
  Future<bool?> marketingOptIn() async {
    final json = await _call('GET', '/preferences');
    final value = json['marketingOptIn'];
    return value is bool ? value : null;
  }

  @override
  Future<List<InboxItem>> inbox() async {
    final json = await _call('GET', '/inbox');
    return asMapList(json['items']).map(InboxItem.fromJson).toList();
  }

  @override
  Future<void> markSeen(List<String> ids) async {
    if (ids.isEmpty) return;
    await _call('POST', '/inbox/seen', body: {'ids': ids});
  }
}
