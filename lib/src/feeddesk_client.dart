import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'core/api_client.dart';
import 'core/board/board_api.dart';
import 'core/chat/chat_api.dart';
import 'core/chat/chat_models.dart';
import 'core/chat/chat_store.dart';
import 'core/error_hooks.dart';
import 'core/feedback/my_feedback.dart';
import 'core/feedback_service.dart';
import 'core/http_client.dart';
import 'core/key_value_store.dart';
import 'core/models.dart';
import 'core/navigation.dart';
import 'core/pii_masker.dart';
import 'core/push/engagement_api.dart';
import 'core/push/feeddesk_link.dart';
import 'core/push/inbox_controller.dart';
import 'core/push/inbox_models.dart';
import 'core/realtime/realtime_client.dart';
import 'core/realtime/realtime_connection.dart';
import 'core/retention/offer_presenter.dart';
import 'core/retention/retention_api.dart';
import 'core/session.dart';
import 'core/telemetry.dart';
import 'i18n/feeddesk_strings.dart';
import 'i18n/strings.g.dart';
import 'platform/device_context.dart';
import 'platform/shake_detector.dart';

typedef FeedDeskAttachmentPicker =
    Future<FeedDeskAttachment?> Function(BuildContext context);

abstract interface class FeedDeskMediaPicker {
  Future<List<FeedDeskAttachment>> pickImages(
    BuildContext context, {
    required int limit,
  });

  Future<FeedDeskAttachment?> pickPdf(BuildContext context);
}

typedef FeedDeskLinkHandler = void Function(Uri uri);

abstract interface class FeedDeskPresenter {
  void present(FeedDeskRoute route);

  void dismiss();

  bool get isPresenting;
}

class FeedDeskOptions {
  const FeedDeskOptions({
    required this.key,
    this.apiUrl = defaultApiUrl,
    this.language,
    this.theme,
    this.brandColor,
    this.piiMasking,
    this.captureErrors = true,
    this.attachmentPicker,
    this.mediaPicker,
    this.onOpenLink,
    this.onOfferTapped,
    this.offerDelegate,
  });

  static const defaultApiUrl = 'https://api.feeddesk.app';
  static const navy = Color(0xFF14213D);
  static const coral = Color(0xFFFF6B4A);

  final String key;
  final String apiUrl;
  final String? language;
  final FeedDeskThemeMode? theme;
  final Color? brandColor;
  final bool? piiMasking;
  final bool captureErrors;
  final FeedDeskAttachmentPicker? attachmentPicker;
  final FeedDeskMediaPicker? mediaPicker;
  final FeedDeskLinkHandler? onOpenLink;
  final FeedDeskOfferHandler? onOfferTapped;
  final FeedDeskOfferDelegate? offerDelegate;
}

class FeedDeskClient extends ChangeNotifier {
  FeedDeskClient(
    this.options, {
    http.Client? httpClient,
    KeyValueStore? store,
    DeviceContextProvider? deviceContext,
    AccelerationSource? accelerationSource,
    this.customContext,
    Map<String, Map<String, String>>? catalog,
    String Function()? deviceLocale,
    DateTime Function()? clock,
    RealtimeConnectionFactory? realtimeConnection,
    BoardApi? boardApi,
    ChatApi? chatApi,
    EngagementApi? engagementApi,
    MyFeedbackApi? myFeedbackApi,
    RetentionApi? retentionApi,
    this.warmUpDelay = const Duration(milliseconds: 1500),
  }) : _catalog = catalog ?? feedDeskStrings,
       _deviceLocale = deviceLocale ?? _platformLocale,
       _clock = clock ?? DateTime.now,
       telemetry = Telemetry(clock: clock),
       device = deviceContext ?? PluginDeviceContextProvider() {
    _language = options.language;
    _theme = options.theme;
    _brandColor = options.brandColor;
    api = FeedDeskApiClient(
      apiUrl: options.apiUrl,
      publishableKey: options.key,
      acceptLanguage: () => languageTag,
      httpClient: httpClient,
    );
    session = SessionManager(
      api: api,
      store: store ?? SharedPreferencesStore(),
      environment: _environment,
      scope: '${options.apiUrl}|${options.key}',
      clock: clock,
    );
    feedback = FeedbackService(
      api: api,
      session: session,
      telemetry: telemetry,
      device: device,
      locale: () => languageTag,
      timezone: () => ianaLikeTimezone(_clock()),
      viewport: _viewport,
      masker: () => masker,
      customContext: customContext,
    );
    _shake = ShakeDetector(onShake: () => show(), source: accelerationSource);
    board = boardApi ?? RestBoardApi(api: api, session: session);
    realtime = RealtimeClient(
      session: session,
      publishableKey: options.key,
      uri: api.socketUri,
      connectionFactory: realtimeConnection,
      clock: clock,
    );
    chat = ChatStore(
      api: chatApi ?? RestChatApi(api: api, session: session),
      realtime: realtime,
      context: feedback.buildContext,
      clock: clock,
    );
    engagement = engagementApi ?? RestEngagementApi(api: api, session: session);
    inbox = InboxController(engagement, clock: clock);
    myFeedback = myFeedbackApi ?? RestMyFeedbackApi(api: api, session: session);
    retention = retentionApi ?? RestRetentionApi(api: api, session: session);
    offers = OfferPresenter(
      retention,
      handler: options.onOfferTapped,
      delegate: options.offerDelegate,
    );
    inbox.items.addListener(_syncUnread);
    chat.unread.addListener(_syncUnread);
    chat.addListener(_syncUnread);
    session.config.addListener(_onConfigChanged);
  }

  final FeedDeskOptions options;
  final Telemetry telemetry;
  final DeviceContextProvider device;
  final Map<String, Object?> Function()? customContext;
  final Map<String, Map<String, String>> _catalog;
  final String Function() _deviceLocale;
  final DateTime Function() _clock;

  late final FeedDeskApiClient api;
  late final SessionManager session;
  late final FeedbackService feedback;
  late final ShakeDetector _shake;
  late final BoardApi board;
  late final RealtimeClient realtime;
  late final ChatStore chat;
  late final EngagementApi engagement;
  late final InboxController inbox;
  late final MyFeedbackApi myFeedback;
  late final RetentionApi retention;
  late final OfferPresenter offers;
  final Set<String> _surveysPresented = {};
  String? _revenueCatAppUserId;
  bool _preferencesLoaded = false;
  final Duration? warmUpDelay;

  final ValueNotifier<int> unreadCount = ValueNotifier(0);
  final ValueNotifier<int> chatUnreadCount = ValueNotifier(0);
  final ValueNotifier<bool?> marketingOptIn = ValueNotifier(null);

  FeedDeskPresenter? _presenter;
  FeedDeskRoute? _pendingRoute;
  FeedDeskRoute? _presentedRoute;
  FeedDeskRoute? _warnedRoute;
  PushRegistration? _push;
  Timer? _warmUp;
  bool _warmedUp = false;
  String? _language;
  FeedDeskThemeMode? _theme;
  Color? _brandColor;
  bool? _shakeOverride;

  static String _platformLocale() =>
      PlatformDispatcher.instance.locale.toLanguageTag();

  void start() {
    if (options.captureErrors) {
      ErrorHooks.install(telemetry);
    }
    FeedDeskHttpClient.defaultSink = telemetry.network;
    Timer.run(
      () => unawaited(
        session.load().then((_) {
          marketingOptIn.value ??= session.identity.marketingOptIn;
        }),
      ),
    );
  }

  List<FeedDeskTab> get availableTabs => FeedDeskTab.available(remoteConfig);

  List<FeedDeskTab>? get activeTabRestriction =>
      (_presenter?.isPresenting ?? false) ? _presentedRoute?.restriction : null;

  List<FeedDeskTab> supportTabs([List<FeedDeskTab>? requested]) =>
      FeedDeskTabResolution.supportRows(
        configKnown: remoteConfig != null,
        visible: availableTabs,
        requested: requested,
      );

  FeedDeskAttachmentPicker? get attachmentPicker => options.attachmentPicker;

  FeedDeskMediaPicker? get mediaPicker => options.mediaPicker;

  RemoteConfig? get remoteConfig => session.config.value;

  String get languageTag {
    final explicit = _language;
    if (explicit != null && explicit.isNotEmpty && explicit != 'auto') {
      return explicit;
    }
    return _deviceLocale();
  }

  FeedDeskStrings get strings =>
      FeedDeskStrings(languageTag, catalog: _catalog);

  FeedDeskThemeMode get themeMode =>
      _theme ?? remoteConfig?.theme ?? FeedDeskThemeMode.auto;

  Color get brandColor =>
      _brandColor ?? remoteConfig?.brandColor ?? FeedDeskOptions.navy;

  FeedDeskAppearance get appearance =>
      remoteConfig?.appearance ?? FeedDeskAppearance.empty;

  bool get hasLocalBrandColor => _brandColor != null;

  Color brandColorFor(Brightness brightness) =>
      _brandColor ?? appearance.paletteFor(brightness).primary ?? brandColor;

  PiiMasker get masker => PiiMasker(
    enabled: options.piiMasking ?? remoteConfig?.piiMasking ?? true,
  );

  bool get shakeEnabled => _shakeOverride ?? remoteConfig?.shakeToOpen ?? true;

  bool get shakeListening => _shake.isRunning;

  bool get showLauncher => remoteConfig?.showLauncher ?? false;

  String get launcherPosition => remoteConfig?.position ?? 'bottom-right';

  String? get knownEmail => session.identity.email;

  Future<IdentityEnvironment> _environment() async {
    final snapshot = await device.snapshot();
    return IdentityEnvironment(
      locale: effectiveLocale,
      timezone: ianaLikeTimezone(_clock()),
      platform: platformWireName(),
      country: deviceCountryCode(),
      appVersion: snapshot.appVersion,
    );
  }

  Size? _viewport() {
    final view = PlatformDispatcher.instance.implicitView;
    if (view == null || view.devicePixelRatio == 0) return null;
    return view.physicalSize / view.devicePixelRatio;
  }

  void attachPresenter(FeedDeskPresenter presenter) {
    _presenter = presenter;
    _syncShake();
    _scheduleWarmUp();
    final pending = _pendingRoute;
    if (pending != null) {
      _pendingRoute = null;
      Timer.run(() => open(pending));
    }
  }

  void detachPresenter(FeedDeskPresenter presenter) {
    if (identical(_presenter, presenter)) {
      _presenter = null;
      _warmUp?.cancel();
      _warmUp = null;
      _syncShake();
    }
  }

  void _scheduleWarmUp() {
    final delay = warmUpDelay;
    if (_warmedUp || delay == null || _warmUp != null) return;
    _warmUp = Timer(delay, () {
      _warmUp = null;
      _warmedUp = true;
      unawaited(_engage(force: true));
    });
  }

  String get effectiveLocale => strings.locale;

  Future<void> _engage({bool force = false}) async {
    await refreshInbox(force: force);
    await checkPendingSurvey();
  }

  Future<void> refreshInbox({bool force = false}) async {
    try {
      await session.token();
    } catch (_) {
      return;
    }
    await inbox.refresh(force: force);
    _presentSurveyFromInbox();
  }

  void onAppResumed() {
    if (_warmedUp) unawaited(_engage());
  }

  bool get _retentionActive =>
      (remoteConfig?.retentionEnabled ?? false) &&
      session.identity.userId != null;

  Future<bool> checkPendingSurvey() async {
    if (!_retentionActive || _presenter == null || _presenter!.isPresenting) {
      return false;
    }
    try {
      final survey = await retention.pending();
      if (survey == null) return false;
      return presentSurvey(survey.id);
    } catch (_) {
      return false;
    }
  }

  void _presentSurveyFromInbox() {
    for (final item in inbox.items.value) {
      if (item.kind != 'survey') continue;
      final id = item.link?.id;
      if (id != null && presentSurvey(id)) return;
    }
  }

  bool presentSurvey(String surveyId) {
    final presenter = _presenter;
    if (!_surveysPresented.add(surveyId)) return false;
    if (presenter != null && presenter.isPresenting) {
      _surveysPresented.remove(surveyId);
      return false;
    }
    open(FeedDeskRoute.survey(surveyId));
    return true;
  }

  void setOfferHandler(FeedDeskOfferHandler? handler) =>
      offers.handler = handler;

  void setOfferDelegate(FeedDeskOfferDelegate? delegate) =>
      offers.delegate = delegate;

  void setOfferResultListener(FeedDeskOfferResultListener? listener) =>
      offers.resultListener = listener;

  void setRevenueCatAppUserId(String? appUserId) {
    if (appUserId == null || appUserId.isEmpty) return;
    if (_revenueCatAppUserId == appUserId &&
        session.identity.revenueCatAppUserId == appUserId) {
      return;
    }
    _revenueCatAppUserId = appUserId;
    session.updateIdentity(
      session.identity.copyWith(revenueCatAppUserId: appUserId),
    );
    session.identifyInBackground();
  }

  Future<void> loadPreferences() async {
    if (_preferencesLoaded) return;
    _preferencesLoaded = true;
    try {
      final value = await engagement.marketingOptIn();
      if (value != null) marketingOptIn.value = value;
    } catch (_) {
      _preferencesLoaded = false;
    }
  }

  void show({
    FeedDeskTab? tab,
    FeedbackType? type,
    bool exclusive = false,
    List<FeedDeskTab>? tabs,
  }) => open(
    FeedDeskRoute(
      tab: tab,
      feedbackType: type,
      restriction: tabs ?? (exclusive && tab != null ? [tab] : null),
    ),
  );

  void openChat() => open(const FeedDeskRoute(tab: FeedDeskTab.chat));

  void open(FeedDeskRoute route) {
    final presenter = _presenter;
    if (presenter == null) {
      _pendingRoute = route;
      debugPrint(
        'FeedDesk: show() needs a FeedDeskScope above your app. '
        'Wrap your app: runApp(FeedDeskScope(child: MyApp())).',
      );
      return;
    }
    if (presenter.isPresenting &&
        route.isPlain &&
        activeTabRestriction == null) {
      return;
    }
    telemetry.breadcrumb(BreadcrumbType.event, 'feeddesk.show', {
      if (route.tab != null) 'tab': route.tab!.wireName,
    });
    _presentedRoute = route;
    presenter.present(route);
    _warnUnresolvedRestriction();
    session.identifyInBackground();
  }

  void _warnUnresolvedRestriction() {
    final route = _presentedRoute;
    final requested = activeTabRestriction;
    if (route == null || requested == null || remoteConfig == null) return;
    if (identical(_warnedRoute, route)) return;
    if (!route.resolveTabs(availableTabs).fellBack) return;
    _warnedRoute = route;
    debugPrint(
      'FeedDesk: none of the requested tabs '
      '(${requested.map((tab) => tab.wireName).join(', ')}) '
      'are enabled for this project; showing all tabs.',
    );
  }

  bool handleDeepLink(Uri uri) {
    final link = FeedDeskLink.fromUri(uri);
    return link != null && _openLink(link);
  }

  bool handleNotification(Map<Object?, Object?> data) {
    final link = FeedDeskLink.fromNotification(data);
    if (link == null) return false;
    return _openLink(
      link,
      offer: RetentionOffer.fromJson(FeedDeskLink.notificationPayload(data)),
    );
  }

  bool openInboxItem(InboxItem item) {
    final link = item.link;
    final offer = RetentionOffer.fromJson(item.payload);
    unawaited(inbox.markSeen([item.id]));
    return link != null && _openLink(link, offer: offer, markSeen: false);
  }

  RetentionOffer? _inboxOffer(FeedDeskLink link) {
    for (final item in inbox.items.value) {
      if (!item.matches(link)) continue;
      final offer = RetentionOffer.fromJson(item.payload);
      if (offer != null) return offer;
    }
    return null;
  }

  bool _openLink(
    FeedDeskLink link, {
    RetentionOffer? offer,
    bool markSeen = true,
  }) {
    if (link.type == FeedDeskLinkType.offer) {
      final resolved = offer ?? _inboxOffer(link);
      if (resolved == null) return false;
      if (markSeen) unawaited(_markLinkSeen(link));
      _openOffer(resolved);
      return true;
    }
    if (markSeen) unawaited(_markLinkSeen(link));
    final route = FeedDeskRoute.fromLink(link);
    if (route == null) return false;
    final surveyId = route.surveyId;
    if (surveyId != null) _surveysPresented.add(surveyId);
    open(route);
    return true;
  }

  void _openOffer(RetentionOffer offer) {
    final config = remoteConfig;
    if (config == null) {
      unawaited(_openOfferWhenConfigured(offer));
      return;
    }
    if (config.retentionEnabled) open(FeedDeskRoute.offer(offer));
  }

  Future<void> _openOfferWhenConfigured(RetentionOffer offer) async {
    try {
      await session.token();
    } catch (_) {
      return;
    }
    if (remoteConfig?.retentionEnabled ?? false) {
      open(FeedDeskRoute.offer(offer));
    }
  }

  Future<void> _markLinkSeen(FeedDeskLink link) async {
    try {
      await session.token();
    } catch (_) {
      return;
    }
    await inbox.markLinkSeen(link);
  }

  Future<void> setPushToken(
    String token, {
    FeedDeskPushPlatform? platform,
    FeedDeskPushProvider? provider,
    bool? sandbox,
  }) async {
    final resolved = platform ?? _defaultPushPlatform();
    final registration = PushRegistration(
      token: token,
      platform: resolved,
      provider: provider ?? FeedDeskPushProvider.defaultFor(resolved),
      sandbox: sandbox,
    );
    _push = registration;
    await _registerPush(registration);
  }

  Future<void> _registerPush(PushRegistration registration) async {
    try {
      await engagement.registerPushToken(
        registration,
        locale: effectiveLocale,
        timezone: ianaLikeTimezone(_clock()),
      );
    } catch (error) {
      debugPrint('FeedDesk: push token registration failed: $error');
    }
  }

  Future<void> removePushToken([String? token]) async {
    final target = token ?? _push?.token;
    if (target == null) return;
    if (_push?.token == target) _push = null;
    try {
      await engagement.removePushToken(target);
    } catch (_) {}
  }

  static FeedDeskPushPlatform _defaultPushPlatform() {
    if (kIsWeb) return FeedDeskPushPlatform.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => FeedDeskPushPlatform.ios,
      _ => FeedDeskPushPlatform.android,
    };
  }

  void _syncUnread() {
    final items = inbox.items.value;
    final nonChat = items.where((item) => !item.isChat).length;
    final chatUnread = chat.loaded
        ? chat.unread.value
        : items.where((item) => item.isChat).length;
    chatUnreadCount.value = chatUnread;
    unreadCount.value = nonChat + chatUnread;
  }

  void hide() => _presenter?.dismiss();

  void identify(
    String? userId, {
    Map<String, Object?>? traits,
    String? email,
    String? name,
    String? revenueCatAppUserId,
  }) {
    final limited = UserIdentity.limitTraits(traits);
    session.updateIdentity(
      UserIdentity(
        userId: userId,
        email: email ?? limited['email'] as String?,
        name: name ?? limited['name'] as String?,
        traits: limited,
        revenueCatAppUserId: revenueCatAppUserId ?? _revenueCatAppUserId,
        marketingOptIn: session.identity.marketingOptIn,
      ),
    );
    unawaited(_afterIdentify());
    notifyListeners();
  }

  Future<void> _afterIdentify() async {
    try {
      await session.token();
    } catch (_) {
      return;
    }
    final push = _push;
    if (push != null) await _registerPush(push);
    if (_warmedUp) await inbox.refresh(force: true);
    if (realtime.isActive) await realtime.reconnect();
  }

  Future<void> reset() async {
    final push = _push;
    if (push != null) await removePushToken(push.token);
    await session.reset();
    telemetry.clear();
    inbox.clear();
    chat.clear();
    marketingOptIn.value = null;
    if (realtime.isActive) await realtime.reconnect();
    if (push != null) {
      _push = push;
      await _registerPush(push);
    }
    notifyListeners();
  }

  Future<bool> setMarketingOptIn(bool optIn) async {
    final previous = marketingOptIn.value;
    marketingOptIn.value = optIn;
    session.updateIdentity(session.identity.copyWith(marketingOptIn: optIn));
    try {
      final confirmed = await engagement.setMarketingOptIn(optIn);
      marketingOptIn.value = confirmed;
      return confirmed == optIn;
    } catch (error) {
      debugPrint('FeedDesk: marketing preference failed: $error');
      marketingOptIn.value = previous;
      return false;
    }
  }

  void log(String message, [FeedDeskLogLevel level = FeedDeskLogLevel.info]) {
    telemetry.log(message, level);
    telemetry.breadcrumb(BreadcrumbType.log, message, {
      'level': level.wireName,
    });
  }

  void track(String event, [Map<String, Object?>? data]) {
    telemetry.breadcrumb(BreadcrumbType.event, event, data);
  }

  void setScreen(String name) => telemetry.screen(name);

  void enableShakeToOpen(bool enabled) {
    _shakeOverride = enabled;
    _syncShake();
  }

  void setLanguage(String? language) {
    _language = language;
    notifyListeners();
  }

  void setTheme(FeedDeskThemeMode? theme) {
    _theme = theme;
    notifyListeners();
  }

  void setBrandColor(Color? color) {
    _brandColor = color;
    notifyListeners();
  }

  void _onConfigChanged() {
    _syncShake();
    _warnUnresolvedRestriction();
    notifyListeners();
  }

  void _syncShake() {
    final shouldListen = _presenter != null && shakeEnabled;
    if (shouldListen) {
      _shake.start();
    } else {
      _shake.stop();
    }
  }

  @override
  void dispose() {
    session.config.removeListener(_onConfigChanged);
    _warmUp?.cancel();
    inbox.items.removeListener(_syncUnread);
    chat.unread.removeListener(_syncUnread);
    chat.removeListener(_syncUnread);
    realtime.dispose();
    chat.dispose();
    inbox.dispose();
    unreadCount.dispose();
    chatUnreadCount.dispose();
    marketingOptIn.dispose();
    _shake.stop();
    if (FeedDeskHttpClient.defaultSink == telemetry.network) {
      FeedDeskHttpClient.defaultSink = null;
    }
    ErrorHooks.detach(telemetry);
    api.close();
    super.dispose();
  }
}
