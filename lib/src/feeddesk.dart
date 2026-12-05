import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'core/key_value_store.dart';
import 'core/models.dart';
import 'core/navigation.dart';
import 'core/push/engagement_api.dart';
import 'core/retention/offer_presenter.dart';
import 'feeddesk_client.dart';
import 'platform/device_context.dart';
import 'platform/shake_detector.dart';

class FeedDesk {
  FeedDesk._();

  static FeedDeskClient? _client;

  static final ValueNotifier<FeedDeskClient?> clientListenable =
      ValueNotifier<FeedDeskClient?>(null);

  static bool get isInitialized => _client != null;

  static FeedDeskClient? get maybeClient => _client;

  static FeedDeskClient get client {
    final client = _client;
    if (client == null) {
      throw StateError('FeedDesk.init() must be called first.');
    }
    return client;
  }

  static Future<void> init({
    required String key,
    String apiUrl = FeedDeskOptions.defaultApiUrl,
    String? language,
    FeedDeskThemeMode? theme,
    Color? brandColor,
    bool? piiMasking,
    bool captureErrors = true,
    Map<String, Object?> Function()? customContext,
    FeedDeskAttachmentPicker? attachmentPicker,
    FeedDeskMediaPicker? mediaPicker,
    FeedDeskLinkHandler? onOpenLink,
    FeedDeskOfferHandler? onOfferTapped,
    FeedDeskOfferDelegate? offerDelegate,
    @visibleForTesting http.Client? httpClient,
    @visibleForTesting KeyValueStore? store,
    @visibleForTesting DeviceContextProvider? deviceContext,
    @visibleForTesting AccelerationSource? accelerationSource,
  }) {
    WidgetsFlutterBinding.ensureInitialized();
    _client?.dispose();
    final client = FeedDeskClient(
      FeedDeskOptions(
        key: key,
        apiUrl: apiUrl,
        language: language,
        theme: theme,
        brandColor: brandColor,
        piiMasking: piiMasking,
        captureErrors: captureErrors,
        attachmentPicker: attachmentPicker,
        mediaPicker: mediaPicker,
        onOpenLink: onOpenLink,
        onOfferTapped: onOfferTapped,
        offerDelegate: offerDelegate,
      ),
      httpClient: httpClient,
      store: store,
      deviceContext: deviceContext,
      accelerationSource: accelerationSource,
      customContext: customContext,
    )..start();
    _client = client;
    clientListenable.value = client;
    return SynchronousFuture<void>(null);
  }

  static void identify(
    String? userId, {
    Map<String, Object?>? traits,
    String? email,
    String? name,
    String? revenueCatAppUserId,
  }) => _client?.identify(
    userId,
    traits: traits,
    email: email,
    name: name,
    revenueCatAppUserId: revenueCatAppUserId,
  );

  static Future<void> reset() => _client?.reset() ?? Future<void>.value();

  static void show({
    FeedDeskTab? tab,
    FeedbackType? type,
    bool exclusive = false,
    List<FeedDeskTab>? tabs,
  }) {
    final client = _client;
    if (client == null) {
      debugPrint('FeedDesk: call FeedDesk.init() before show().');
      return;
    }
    client.show(tab: tab, type: type, exclusive: exclusive, tabs: tabs);
  }

  static void openChat() => _client?.openChat();

  static final ValueNotifier<int> _noUnread = ValueNotifier(0);

  static ValueListenable<int> get unreadCount =>
      _client?.unreadCount ?? _noUnread;

  static Future<void> setPushToken(
    String token, {
    FeedDeskPushPlatform? platform,
    FeedDeskPushProvider? provider,
    bool? sandbox,
  }) =>
      _client?.setPushToken(
        token,
        platform: platform,
        provider: provider,
        sandbox: sandbox,
      ) ??
      Future<void>.value();

  static Future<void> removePushToken([String? token]) =>
      _client?.removePushToken(token) ?? Future<void>.value();

  static bool handleNotification(Map<Object?, Object?> data) =>
      _client?.handleNotification(data) ?? false;

  static bool handleDeepLink(Uri uri) => _client?.handleDeepLink(uri) ?? false;

  static void setOfferHandler(FeedDeskOfferHandler? handler) =>
      _client?.setOfferHandler(handler);

  static void setOfferDelegate(FeedDeskOfferDelegate? delegate) =>
      _client?.setOfferDelegate(delegate);

  static void setOfferResultListener(FeedDeskOfferResultListener? listener) =>
      _client?.setOfferResultListener(listener);

  static void setRevenueCatAppUserId(String? appUserId) =>
      _client?.setRevenueCatAppUserId(appUserId);

  static Future<bool> checkPendingSurvey() =>
      _client?.checkPendingSurvey() ?? Future<bool>.value(false);

  static Future<void> refreshInbox() =>
      _client?.refreshInbox(force: true) ?? Future<void>.value();

  static void hide() => _client?.hide();

  static void log(
    String message, [
    FeedDeskLogLevel level = FeedDeskLogLevel.info,
  ]) => _client?.log(message, level);

  static void track(String event, [Map<String, Object?>? data]) =>
      _client?.track(event, data);

  static void setScreen(String name) => _client?.setScreen(name);

  static Future<bool> setMarketingOptIn(bool optIn) =>
      _client?.setMarketingOptIn(optIn) ?? Future<bool>.value(false);

  static void enableShakeToOpen(bool enabled) =>
      _client?.enableShakeToOpen(enabled);

  static void setLanguage(String? language) => _client?.setLanguage(language);

  static void setTheme(FeedDeskThemeMode? theme) => _client?.setTheme(theme);

  static void setBrandColor(Color? color) => _client?.setBrandColor(color);

  @visibleForTesting
  static void debugReset() {
    _client?.dispose();
    _client = null;
    clientListenable.value = null;
  }
}
