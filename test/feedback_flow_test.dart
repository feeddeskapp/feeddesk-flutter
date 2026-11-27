import 'dart:async';

import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:feeddesk_flutter/src/ui/screenshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import 'support/fakes.dart';

Future<FakeBackend> pumpHost(
  WidgetTester tester, {
  required Responder responder,
}) async {
  final backend = FakeBackend(responder);
  await FeedDesk.init(
    key: 'pk_test',
    apiUrl: 'http://localhost:17430',
    language: 'tr',
    captureErrors: false,
    httpClient: backend.client,
    store: MemoryStore(),
    deviceContext: FakeDeviceContext(),
    accelerationSource: () => const Stream<List<double>>.empty(),
  );
  await tester.pumpWidget(
    FeedDeskScope(
      showLauncher: false,
      screenshotCapture: (_) async => const ScreenshotState.failed(),
      child: MaterialApp(
        navigatorObservers: [FeedDeskNavigatorObserver()],
        initialRoute: 'HomeScreen',
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: settings,
          builder: (_) => const Scaffold(body: Center(child: Text('Host'))),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return backend;
}

http.Response http201(RecordedRequest request) =>
    request.path == '/sdk/v1/identify'
    ? FakeBackend.identifyOk()
    : FakeBackend.json(201, {'id': 'fb-1', 'number': 7});

void main() {
  tearDown(FeedDesk.debugReset);

  testWidgets('general feedback: validation, rating and submit', (
    tester,
  ) async {
    final backend = await pumpHost(
      tester,
      responder: (request, _) => http201(request),
    );

    FeedDesk.show();
    await tester.pumpAndSettle();
    expect(find.text('Size nasıl yardımcı olabiliriz?'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Hata bildir')), findsOneWidget);

    await tester.tap(find.text('Yorum yap'));
    await tester.pumpAndSettle();
    expect(find.text('Deneyiminizi puanlayın'), findsOneWidget);
    expect(find.byKey(const ValueKey('feeddesk.title')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('feeddesk.send')));
    await tester.pumpAndSettle();
    expect(find.text('Lütfen bir mesaj yazın.'), findsOneWidget);
    expect(backend.paths.where((p) => p.endsWith('/feedback')), isEmpty);

    await tester.tap(find.byKey(const ValueKey('feeddesk.rating.4')));
    await tester.enterText(
      find.byKey(const ValueKey('feeddesk.message')),
      'Harika uygulama',
    );
    await tester.enterText(
      find.byKey(const ValueKey('feeddesk.email')),
      'ben@ornek.com',
    );
    await tester.pump();
    expect(find.text('4/5'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('feeddesk.send')));
    await tester.tap(find.byKey(const ValueKey('feeddesk.send')));
    await tester.pumpAndSettle();

    expect(find.text('Teşekkürler!'), findsOneWidget);
    final feedback = backend.requests.lastWhere(
      (r) => r.path == '/sdk/v1/feedback',
    );
    final body = feedback.json;
    expect(body['type'], 'general');
    expect(body['rating'], 4);
    expect(body['message'], 'Harika uygulama');
    expect(body['email'], 'ben@ornek.com');
    expect(body.containsKey('title'), isFalse);
    expect((body['context'] as Map)['screen'], 'HomeScreen');

    await tester.tap(find.text('Kapat'));
    await tester.pumpAndSettle();
    expect(find.text('Teşekkürler!'), findsNothing);
    expect(find.text('Host'), findsOneWidget);
  });

  testWidgets('402 shows the unavailable message', (tester) async {
    await pumpHost(
      tester,
      responder: (request, _) => request.path == '/sdk/v1/identify'
          ? FakeBackend.identifyOk()
          : FakeBackend.json(402, {
              'statusCode': 402,
              'code': 'PLAN_LIMIT_REACHED',
              'message': 'limit',
            }),
    );

    FeedDesk.show(type: FeedbackType.bug);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('feeddesk.title')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('feeddesk.message')),
      'Kaydet çalışmıyor',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('feeddesk.send')));
    await tester.tap(find.byKey(const ValueKey('feeddesk.send')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Geri bildirim şu anda gönderilemiyor. Lütfen daha sonra tekrar deneyin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Tekrar dene'), findsOneWidget);
  });

  testWidgets('RTL catalog renders the sheet right-to-left', (tester) async {
    final backend = FakeBackend((request, _) => http201(request));
    final client = FeedDeskClient(
      const FeedDeskOptions(key: 'pk_test', captureErrors: false),
      httpClient: backend.client,
      store: MemoryStore(),
      deviceContext: FakeDeviceContext(),
      accelerationSource: () => const Stream<List<double>>.empty(),
      deviceLocale: () => 'ar-EG',
      catalog: const {
        'tr': {'home.title': 'Size nasıl yardımcı olabiliriz?'},
        'ar': {'home.title': 'AR_HOME'},
      },
    );
    addTearDown(client.dispose);
    await tester.pumpWidget(
      FeedDeskScope(
        client: client,
        showLauncher: false,
        screenshotCapture: (_) async => const ScreenshotState.failed(),
        child: const MaterialApp(home: Scaffold(body: Text('Host'))),
      ),
    );
    client.show();
    await tester.pumpAndSettle();
    final title = find.text('AR_HOME');
    expect(title, findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    expect(
      Directionality.of(tester.element(find.text('Host'))),
      TextDirection.ltr,
    );
  });

  testWidgets('Hebrew catalog renders right-to-left', (tester) async {
    await pumpHost(tester, responder: (request, _) => http201(request));
    FeedDesk.setLanguage('he');
    FeedDesk.show();
    await tester.pumpAndSettle();
    final title = find.text(FeedDeskStrings('he').t('home.title'));
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
  });
}
