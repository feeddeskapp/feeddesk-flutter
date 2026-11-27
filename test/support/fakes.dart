import 'dart:async';
import 'dart:convert';

import 'package:feeddesk_flutter/src/core/api_client.dart';
import 'package:feeddesk_flutter/src/core/push/engagement_api.dart';
import 'package:feeddesk_flutter/src/core/push/inbox_models.dart';
import 'package:feeddesk_flutter/src/core/realtime/realtime_connection.dart';
import 'package:feeddesk_flutter/src/platform/device_context.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeDeviceContext implements DeviceContextProvider {
  @override
  Future<DeviceSnapshot> snapshot() async => const DeviceSnapshot(
    device: 'iPhone15,2',
    deviceModel: 'iPhone 14 Pro',
    os: 'iOS',
    osVersion: '18.1',
    appVersion: '2.3.0',
    buildNumber: '230',
  );
}

class RecordedRequest {
  RecordedRequest(this.request, this.body);

  final http.BaseRequest request;
  final String body;

  String get path => request.url.path;

  Map<String, Object?> get json => jsonDecode(body) as Map<String, Object?>;
}

typedef Responder = http.Response Function(RecordedRequest request, int call);

class FakeBackend {
  FakeBackend(this.responder);

  final Responder responder;
  final List<RecordedRequest> requests = [];

  late final http.Client client = MockClient((request) async {
    final recorded = RecordedRequest(
      request,
      utf8.decode(request.bodyBytes, allowMalformed: true),
    );
    requests.add(recorded);
    return responder(recorded, requests.length);
  });

  List<String> get paths => requests.map((r) => r.path).toList();

  static http.Response json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  static http.Response identifyOk([
    String token = 'tok-1',
    Map<String, Object?> features = const {'feedback': true},
  ]) => json(200, {
    'endUserId': 'eu-1',
    'token': token,
    'expiresAt': DateTime.now()
        .add(const Duration(days: 30))
        .toUtc()
        .toIso8601String(),
    'config': {
      'project': {
        'id': 'p1',
        'name': 'Demo',
        'brandColor': '#14213D',
        'defaultLanguage': 'tr',
      },
      'features': features,
      'privacy': {'piiMasking': true},
      'widget': {
        'position': 'bottom-right',
        'theme': 'auto',
        'showLauncher': false,
        'shakeToOpen': false,
      },
    },
  });
}

class FakeRealtimeConnection implements RealtimeConnection {
  final StreamController<RealtimeEvent> controller =
      StreamController<RealtimeEvent>.broadcast(sync: true);
  final List<Map<String, Object?>> connects = [];
  final List<(String, Map<String, Object?>)> emitted = [];
  bool disposed = false;

  @override
  Stream<RealtimeEvent> get events => controller.stream;

  @override
  void connect(Map<String, Object?> auth) => connects.add(auth);

  @override
  void emit(String event, Map<String, Object?> data) =>
      emitted.add((event, data));

  @override
  void disconnect() {}

  @override
  void dispose() => disposed = true;

  void server(String name, [Map<String, Object?> data = const {}]) =>
      controller.add(RealtimeEvent(name, data));
}

class FakeEngagementApi implements EngagementApi {
  List<InboxItem> inboxItems = [];
  final List<List<String>> seen = [];
  final List<PushRegistration> registered = [];
  final List<String> removed = [];
  final List<bool> marketing = [];
  bool failMarketing = false;

  bool? storedMarketing;

  @override
  Future<bool?> marketingOptIn() async => storedMarketing;

  @override
  Future<List<InboxItem>> inbox() async => inboxItems;

  @override
  Future<void> markSeen(List<String> ids) async => seen.add(ids);

  @override
  Future<void> registerPushToken(
    PushRegistration registration, {
    String? locale,
    String? timezone,
  }) async => registered.add(registration);

  @override
  Future<void> removePushToken(String token) async => removed.add(token);

  @override
  Future<bool> setMarketingOptIn(bool optIn) async {
    if (failMarketing) throw const FeedDeskNetworkException('offline');
    marketing.add(optIn);
    return optIn;
  }
}
