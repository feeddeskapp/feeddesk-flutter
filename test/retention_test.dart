import 'dart:async';

import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/feedback/my_feedback.dart';
import 'package:feeddesk_flutter/src/core/feedback_service.dart';
import 'package:feeddesk_flutter/src/core/navigation.dart';
import 'package:feeddesk_flutter/src/core/retention/offer_presenter.dart';
import 'package:feeddesk_flutter/src/core/retention/retention_api.dart';
import 'package:feeddesk_flutter/src/core/retention/survey_flow.dart';
import 'package:feeddesk_flutter/src/feeddesk_client.dart'
    show FeedDeskPresenter;
import 'package:feeddesk_flutter/src/core/push/inbox_models.dart';
import 'package:feeddesk_flutter/src/i18n/feeddesk_strings.dart';
import 'package:feeddesk_flutter/src/ui/retention/offer_card.dart';
import 'package:feeddesk_flutter/src/ui/screenshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const offer = RetentionOffer(
  impressionId: 'imp-1',
  offeringId: 'winback',
  offerId: 'o-1',
  title: 'Size özel %50',
  message: '3 ay boyunca yarı fiyat',
);

const directOffer = RetentionOffer(
  impressionId: 'imp-2',
  offeringId: 'credits',
  offerId: 'o-2',
  title: '1 şarkı kredisi',
  purchaseMode: FeedDeskOfferPurchaseMode.direct,
  packageId: 'song_credit',
);

class FakeOfferDelegate extends FeedDeskOfferDelegate {
  FakeOfferDelegate({this.price});

  Future<String?>? price;
  Object? priceError;
  final List<FeedDeskOffer> opened = [];
  final List<FeedDeskOffer> priced = [];

  @override
  Future<FeedDeskOfferResult> open(FeedDeskOffer offer) async {
    opened.add(offer);
    return FeedDeskOfferResult.purchased;
  }

  @override
  Future<String?> priceFor(FeedDeskOffer offer) async {
    priced.add(offer);
    if (priceError != null) throw priceError!;
    return price;
  }
}

class FakeRetentionApi implements RetentionApi {
  PendingSurvey? pendingSurvey;
  SurveyAnswerResult result = const SurveyAnswerResult(next: SurveyNext.thanks);
  Object? answerError;
  final List<String> opened = [];
  final List<(SurveyReason, String?)> answers = [];
  final List<(String, OfferEventType)> events = [];

  @override
  Future<PendingSurvey?> pending() async => pendingSurvey;

  @override
  Future<List<SurveyReason>> open(String surveyId) async {
    opened.add(surveyId);
    return SurveyReason.values;
  }

  @override
  Future<SurveyAnswerResult> answer(
    String surveyId,
    SurveyReason reason, {
    String? text,
  }) async {
    answers.add((reason, text));
    if (answerError != null) throw answerError!;
    return result;
  }

  @override
  Future<void> offerEvent(String impressionId, OfferEventType type) async =>
      events.add((impressionId, type));
}

({SurveyFlow flow, FakeRetentionApi api, List<FeedbackDraft> drafts}) build({
  SurveyAnswerResult? result,
  FeedDeskOfferHandler? handler,
}) {
  final api = FakeRetentionApi();
  if (result != null) api.result = result;
  final drafts = <FeedbackDraft>[];
  final flow = SurveyFlow(
    surveyId: 's-1',
    api: api,
    offers: OfferPresenter(api, handler: handler),
    submitFeedback: (draft) async => drafts.add(draft),
  );
  return (flow: flow, api: api, drafts: drafts);
}

class RecordingPresenter implements FeedDeskPresenter {
  final List<FeedDeskRoute> routes = [];
  bool open = false;

  @override
  bool get isPresenting => open;

  @override
  void dismiss() {}

  @override
  void present(FeedDeskRoute route) => routes.add(route);
}

void main() {
  group('SurveyFlow', () {
    test('opens, requires a reason and sends optional text', () async {
      final env = build();
      expect(env.flow.step, SurveyStep.loading);
      await env.flow.start();
      expect(env.api.opened, ['s-1']);
      expect(env.flow.step, SurveyStep.reasons);
      expect(env.flow.reasons.length, 5);

      await env.flow.submit(text: 'x');
      expect(env.api.answers, isEmpty);

      env.flow.select(SurveyReason.other);
      await env.flow.submit(text: 'Taşındım');
      expect(env.api.answers.single, (SurveyReason.other, 'Taşındım'));
      expect(env.flow.step, SurveyStep.thanks);
    });

    test('offer branch: shown, tapped, purchased', () async {
      final tapped = <String>[];
      final env = build(
        result: const SurveyAnswerResult(next: SurveyNext.offer, offer: offer),
        handler: (offeringId) async {
          tapped.add(offeringId);
          return FeedDeskOfferResult.purchased;
        },
      );
      await env.flow.start();
      env.flow.select(SurveyReason.tooExpensive);
      await env.flow.submit();
      expect(env.flow.step, SurveyStep.offer);
      expect(env.api.events, [('imp-1', OfferEventType.shown)]);

      expect(await env.flow.acceptOffer(), FeedDeskOfferResult.purchased);
      expect(tapped, ['winback']);
      expect(env.api.events.map((e) => e.$2), [
        OfferEventType.shown,
        OfferEventType.tapped,
        OfferEventType.purchased,
      ]);
      expect(env.flow.step, SurveyStep.thanks);
    });

    test(
      'offer branch: cancelled paywall stays, dismiss reports and thanks',
      () async {
        final env = build(
          result: const SurveyAnswerResult(
            next: SurveyNext.offer,
            offer: offer,
          ),
          handler: (_) async => FeedDeskOfferResult.cancelled,
        );
        await env.flow.start();
        env.flow.select(SurveyReason.notUsing);
        await env.flow.submit();
        await env.flow.acceptOffer();
        expect(env.flow.step, SurveyStep.offer);
        expect(env.flow.offerUnavailable, isFalse);

        await env.flow.declineOffer();
        expect(env.flow.step, SurveyStep.thanks);
        expect(env.api.events.map((e) => e.$2), [
          OfferEventType.shown,
          OfferEventType.tapped,
          OfferEventType.dismissed,
        ]);
      },
    );

    test('offer without a handler is reported unavailable', () async {
      final env = build(
        result: const SurveyAnswerResult(next: SurveyNext.offer, offer: offer),
      );
      await env.flow.start();
      env.flow.select(SurveyReason.tooExpensive);
      await env.flow.submit();
      expect(await env.flow.acceptOffer(), FeedDeskOfferResult.unavailable);
      expect(env.flow.offerUnavailable, isTrue);
      expect(env.flow.step, SurveyStep.offer);
    });

    test('next=offer without an offer payload falls back to thanks', () {
      final parsed = SurveyAnswerResult.fromJson({
        'next': 'offer',
        'offer': null,
      });
      expect(parsed.next, SurveyNext.thanks);
      final full = SurveyAnswerResult.fromJson({
        'next': 'offer',
        'offer': {
          'offerId': 'o-1',
          'offeringId': 'winback',
          'title': 't',
          'message': 'm',
          'impressionId': 'imp-9',
        },
        'feedbackId': 'f-1',
      });
      expect(full.next, SurveyNext.offer);
      expect(full.offer?.impressionId, 'imp-9');
    });

    test('bug_report branch sends a bug, empty text just finishes', () async {
      final env = build(
        result: const SurveyAnswerResult(next: SurveyNext.bugReport),
      );
      await env.flow.start();
      env.flow.select(SurveyReason.technicalIssue);
      await env.flow.submit();
      expect(env.flow.step, SurveyStep.bugReport);
      await env.flow.submitBug('Ödeme ekranı kapanıyor');
      expect(env.drafts.single.type, FeedbackType.bug);
      expect(env.flow.step, SurveyStep.thanks);

      final empty = build(
        result: const SurveyAnswerResult(next: SurveyNext.bugReport),
      );
      await empty.flow.start();
      empty.flow.select(SurveyReason.technicalIssue);
      await empty.flow.submit();
      await empty.flow.submitBug('  ');
      expect(empty.drafts, isEmpty);
      expect(empty.flow.step, SurveyStep.thanks);
    });

    test('feature_request branch sends a feature request', () async {
      final env = build(
        result: const SurveyAnswerResult(next: SurveyNext.featureRequest),
      );
      await env.flow.start();
      env.flow.select(SurveyReason.missingFeature);
      await env.flow.submit();
      expect(env.flow.step, SurveyStep.featureRequest);
      await env.flow.submitFeature('Excel dışa aktarma');
      expect(env.drafts.single.type, FeedbackType.feature);
      expect(env.drafts.single.message, 'Excel dışa aktarma');
      expect(env.flow.step, SurveyStep.thanks);
    });

    test('answer failure shows error and retry returns to reasons', () async {
      final env = build();
      env.api.answerError = const FeedDeskNetworkException('offline');
      await env.flow.start();
      env.flow.select(SurveyReason.other);
      await env.flow.submit();
      expect(env.flow.step, SurveyStep.error);
      env.flow.retry();
      expect(env.flow.step, SurveyStep.reasons);
      expect(env.flow.selected, SurveyReason.other);
    });
  });

  test('my feedback list and detail parse', () {
    final item = MyFeedbackItem.fromJson({
      'id': 'f1',
      'number': 7,
      'type': 'bug',
      'status': 'closed',
      'title': null,
      'message': 'Ödeme ekranı donuyor\nDetay',
      'mergedInto': {'id': 'f0', 'number': 3},
      'roadmapItem': {'id': 'r1', 'title': 'Fix', 'status': 'released'},
      'comments': [
        {'id': 'c1', 'body': 'Düzeldi', 'fromTeam': true, 'authorName': 'Ayşe'},
      ],
    });
    expect(item.displayTitle, 'Ödeme ekranı donuyor');
    expect(item.replyCount, 1);
    expect(item.mergedIntoNumber, 3);
    expect(item.roadmapItem?.status, 'released');
    expect(item.comments.single.fromTeam, isTrue);
    expect(
      MyFeedbackItem.fromJson({
        'id': 'f2',
        'preview': 'x',
        'replyCount': 2,
      }).replyCount,
      2,
    );
  });

  group('RetentionOffer parsing', () {
    test('missing or unknown purchase mode falls back to paywall', () {
      final legacy = RetentionOffer.fromJson({
        'impressionId': 'imp-1',
        'offeringId': 'winback',
      })!;
      expect(legacy.purchaseMode, FeedDeskOfferPurchaseMode.paywall);
      expect(legacy.packageId, isNull);
      expect(legacy.isDirect, isFalse);
      final unknown = RetentionOffer.fromJson({
        'impressionId': 'imp-1',
        'offeringId': 'winback',
        'purchaseMode': 'sheet',
        'packageId': '',
      })!;
      expect(unknown.purchaseMode, FeedDeskOfferPurchaseMode.paywall);
      expect(unknown.packageId, isNull);
    });

    test('direct offers keep the package id', () {
      final parsed = SurveyAnswerResult.fromJson({
        'next': 'offer',
        'offer': {
          'impressionId': 'imp-2',
          'offeringId': 'credits',
          'offerId': 'o-2',
          'purchaseMode': 'direct',
          'packageId': 'song_credit',
        },
      });
      final offer = parsed.offer!;
      expect(offer.isDirect, isTrue);
      expect(offer.packageId, 'song_credit');
      expect(offer.target.offeringId, 'credits');
      expect(offer.target.purchaseMode, FeedDeskOfferPurchaseMode.direct);
      expect(offer.target.packageId, 'song_credit');
      expect(offer.target.offerId, 'o-2');
    });
  });

  group('OfferPresenter', () {
    test(
      'delegate receives the offer target and prices direct offers',
      () async {
        final api = FakeRetentionApi();
        final delegate = FakeOfferDelegate(price: Future.value('₺49,99'));
        final presenter = OfferPresenter(api, delegate: delegate);
        expect(await presenter.tap(directOffer), FeedDeskOfferResult.purchased);
        expect(delegate.opened.single.packageId, 'song_credit');
        expect(delegate.opened.single.isDirect, isTrue);
        expect(presenter.isPurchased('imp-2'), isTrue);
        expect(await presenter.price(directOffer), '₺49,99');
        expect(await presenter.price(offer), isNull);
        expect(delegate.priced, hasLength(1));
        delegate.price = Future.value('');
        expect(await presenter.price(directOffer), isNull);
        delegate.priceError = StateError('x');
        expect(await presenter.price(directOffer), isNull);
      },
    );

    test('legacy handlers get the offering id and no price', () async {
      final api = FakeRetentionApi();
      final offerings = <String>[];
      final presenter = OfferPresenter(
        api,
        handler: (id) async {
          offerings.add(id);
          return FeedDeskOfferResult.cancelled;
        },
      );
      expect(await presenter.tap(directOffer), FeedDeskOfferResult.cancelled);
      expect(offerings, ['credits']);
      expect(await presenter.price(directOffer), isNull);
      presenter.handler = null;
      expect(presenter.hasHandler, isFalse);
    });

    test('shown and dismissed are reported once per impression', () async {
      final api = FakeRetentionApi();
      final presenter = OfferPresenter(api);
      await presenter.shown(offer);
      await presenter.shown(offer);
      await presenter.dismiss(offer);
      await presenter.dismiss(offer);
      expect(api.events, [
        ('imp-1', OfferEventType.shown),
        ('imp-1', OfferEventType.dismissed),
      ]);
      expect(presenter.isDismissed('imp-1'), isTrue);
    });

    test('handler errors are reported as unavailable', () async {
      final api = FakeRetentionApi();
      final presenter = OfferPresenter(
        api,
        handler: (_) async => throw StateError('x'),
      );
      expect(await presenter.tap(offer), FeedDeskOfferResult.unavailable);
      expect(api.events.single.$2, OfferEventType.tapped);
    });

    test('result listener gets purchased with the tapped offer', () async {
      final presenter = OfferPresenter(
        FakeRetentionApi(),
        delegate: FakeOfferDelegate(),
      );
      final results = <(FeedDeskOffer, FeedDeskOfferResult)>[];
      presenter.resultListener = (offer, result) =>
          results.add((offer, result));
      expect(await presenter.tap(directOffer), FeedDeskOfferResult.purchased);
      expect(results, hasLength(1));
      expect(results.single.$1.packageId, 'song_credit');
      expect(results.single.$1.offerId, 'o-2');
      expect(results.single.$2, FeedDeskOfferResult.purchased);
    });

    test('result listener gets cancelled', () async {
      final presenter = OfferPresenter(
        FakeRetentionApi(),
        handler: (_) async => FeedDeskOfferResult.cancelled,
      );
      final results = <FeedDeskOfferResult>[];
      presenter.resultListener = (_, result) => results.add(result);
      expect(await presenter.tap(offer), FeedDeskOfferResult.cancelled);
      expect(results, [FeedDeskOfferResult.cancelled]);
    });

    test(
      'result listener gets unavailable without a delegate or on errors',
      () async {
        final presenter = OfferPresenter(FakeRetentionApi());
        final results = <(String, FeedDeskOfferResult)>[];
        presenter.resultListener = (offer, result) =>
            results.add((offer.offeringId, result));
        expect(await presenter.tap(offer), FeedDeskOfferResult.unavailable);
        presenter.handler = (_) async => throw StateError('x');
        expect(
          await presenter.tap(directOffer),
          FeedDeskOfferResult.unavailable,
        );
        expect(results, [
          (offer.offeringId, FeedDeskOfferResult.unavailable),
          ('credits', FeedDeskOfferResult.unavailable),
        ]);
      },
    );

    test('a throwing result listener does not break the purchase', () async {
      final api = FakeRetentionApi();
      final presenter = OfferPresenter(api, delegate: FakeOfferDelegate());
      presenter.resultListener = (_, _) => throw StateError('listener');
      expect(await presenter.tap(directOffer), FeedDeskOfferResult.purchased);
      expect(presenter.isPurchased('imp-2'), isTrue);
      expect(api.events.map((e) => e.$2), [
        OfferEventType.tapped,
        OfferEventType.purchased,
      ]);
    });
  });

  group('client survey trigger', () {
    late FakeRetentionApi retention;
    late FeedDeskClient client;
    late RecordingPresenter presenter;
    late FakeBackend backend;
    late FakeEngagementApi engagement;

    setUp(() {
      engagement = FakeEngagementApi();
      retention = FakeRetentionApi()
        ..pendingSurvey = const PendingSurvey(
          id: 's-9',
          reasons: SurveyReason.values,
        );
      backend = FakeBackend(
        (request, _) => FakeBackend.identifyOk('tok-1', {
          'feedback': true,
          'retention': true,
        }),
      );
      client = FeedDeskClient(
        const FeedDeskOptions(key: 'pk_test', captureErrors: false),
        httpClient: backend.client,
        store: MemoryStore(),
        deviceContext: FakeDeviceContext(),
        accelerationSource: () => const Stream<List<double>>.empty(),
        engagementApi: engagement,
        retentionApi: retention,
        warmUpDelay: null,
      );
      presenter = RecordingPresenter();
      client.attachPresenter(presenter);
    });

    tearDown(() => client.dispose());

    test('anonymous users are never surveyed', () async {
      await client.session.token();
      expect(await client.checkPendingSurvey(), isFalse);
      expect(presenter.routes, isEmpty);
    });

    test('identified users get the pending survey once', () async {
      client.identify('user-1');
      await client.session.token();
      expect(client.remoteConfig?.retentionEnabled, isTrue);
      expect(await client.checkPendingSurvey(), isTrue);
      expect(presenter.routes.single.surveyId, 's-9');
      expect(await client.checkPendingSurvey(), isFalse);
      expect(presenter.routes.length, 1);
    });

    test('survey deep link and offer handler injection', () async {
      expect(client.handleDeepLink(Uri.parse('feeddesk://survey/s-2')), isTrue);
      expect(presenter.routes.single.surveyId, 's-2');

      client.setOfferHandler((_) async => FeedDeskOfferResult.purchased);
      expect(await client.offers.tap(offer), FeedDeskOfferResult.purchased);
      expect(retention.events.map((e) => e.$2), [
        OfferEventType.tapped,
        OfferEventType.purchased,
      ]);
    });

    test('offer push opens a standalone offer and marks it seen', () async {
      expect(
        client.handleNotification({
          'feeddesk': {
            'type': 'offer',
            'id': 'o-1',
            'offerId': 'o-1',
            'offeringId': 'winback',
            'title': 'Size özel %50',
            'message': '3 ay boyunca yarı fiyat',
            'impressionId': 'imp-7',
            'messageId': 'inapp-7',
            'deepLink': 'feeddesk://offer/o-1',
          },
        }),
        isTrue,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final route = presenter.routes.single;
      expect(route.offer?.impressionId, 'imp-7');
      expect(route.offer?.offeringId, 'winback');
      expect(route.offer?.title, 'Size özel %50');
      expect(route.offer?.isDirect, isFalse);
      expect(route.isPlain, isFalse);
      expect(engagement.seen.single, ['inapp-7']);
    });

    test('offer inbox item opens the offer from its payload', () async {
      engagement.inboxItems = [
        const InboxItem(
          id: 'inapp-9',
          kind: 'offer',
          title: 'Size özel %50',
          deepLink: 'feeddesk://offer/o-1',
          payload: {
            'type': 'offer',
            'id': 'o-1',
            'offerId': 'o-1',
            'offeringId': 'winback',
            'impressionId': 'imp-9',
          },
        ),
      ];
      await client.refreshInbox(force: true);
      expect(client.inbox.banner.value?.id, 'inapp-9');
      expect(client.handleDeepLink(Uri.parse('feeddesk://offer/o-1')), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(presenter.routes.single.offer?.impressionId, 'imp-9');
      expect(engagement.seen.single, ['inapp-9']);

      presenter.routes.clear();
      engagement.seen.clear();
      await client.refreshInbox(force: true);
      client.inbox.clear();
      await client.refreshInbox(force: true);
      final banner = client.inbox.banner.value!;
      expect(client.openInboxItem(banner), isTrue);
      expect(presenter.routes.single.offer?.impressionId, 'imp-9');
      expect(client.inbox.banner.value, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(engagement.seen.single, ['inapp-9']);
    });

    test('offer links without an offer payload do nothing', () async {
      expect(
        client.handleNotification({
          'feeddesk': {'type': 'offer', 'id': 'o-1'},
        }),
        isFalse,
      );
      expect(client.handleDeepLink(Uri.parse('feeddesk://offer/o-1')), isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(presenter.routes, isEmpty);
      expect(engagement.seen, isEmpty);
    });

    test('identify locale follows the effective SDK language', () async {
      client.setLanguage('de-AT');
      client.identify('user-2');
      await client.session.token();
      expect(client.effectiveLocale, 'de');
      expect(backend.requests.last.json['locale'], 'de');
    });
  });

  test('offer links are ignored when retention is off', () async {
    final backend = FakeBackend(
      (request, _) => FakeBackend.identifyOk('tok-1', {'feedback': true}),
    );
    final client = FeedDeskClient(
      const FeedDeskOptions(key: 'pk_test', captureErrors: false),
      httpClient: backend.client,
      store: MemoryStore(),
      deviceContext: FakeDeviceContext(),
      accelerationSource: () => const Stream<List<double>>.empty(),
      engagementApi: FakeEngagementApi(),
      retentionApi: FakeRetentionApi(),
      warmUpDelay: null,
    );
    addTearDown(client.dispose);
    final presenter = RecordingPresenter();
    client.attachPresenter(presenter);
    client.handleNotification({
      'feeddesk': {
        'type': 'offer',
        'offeringId': 'winback',
        'impressionId': 'imp-1',
      },
    });
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(presenter.routes, isEmpty);
  });

  testWidgets('standalone offer card reports shown, tapped and dismissed', (
    tester,
  ) async {
    final retention = FakeRetentionApi();
    final client = FeedDeskClient(
      const FeedDeskOptions(
        key: 'pk_test',
        captureErrors: false,
        language: 'tr',
      ),
      httpClient: FakeBackend(
        (request, _) => FakeBackend.identifyOk('tok-1', {
          'feedback': true,
          'retention': true,
        }),
      ).client,
      store: MemoryStore(),
      deviceContext: FakeDeviceContext(),
      accelerationSource: () => const Stream<List<double>>.empty(),
      engagementApi: FakeEngagementApi(),
      retentionApi: retention,
      warmUpDelay: null,
    );
    addTearDown(client.dispose);
    final offerings = <String>[];
    client.setOfferHandler((id) async {
      offerings.add(id);
      return FeedDeskOfferResult.cancelled;
    });
    await tester.pumpWidget(
      FeedDeskScope(
        client: client,
        showLauncher: false,
        screenshotCapture: (_) async => const ScreenshotState.failed(),
        child: const MaterialApp(home: Scaffold(body: Text('Host'))),
      ),
    );
    await tester.runAsync(() => client.session.token());
    client.open(const FeedDeskRoute.offer(offer));
    await tester.pumpAndSettle();

    expect(find.text('Size özel %50'), findsOneWidget);
    expect(find.text('3 ay boyunca yarı fiyat'), findsOneWidget);
    expect(retention.events, [('imp-1', OfferEventType.shown)]);

    await tester.tap(find.byKey(const ValueKey('feeddesk.offer.cta')));
    await tester.pumpAndSettle();
    expect(offerings, ['winback']);
    expect(retention.events.last, ('imp-1', OfferEventType.tapped));

    await tester.tap(find.byKey(const ValueKey('feeddesk.offer.dismiss')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('feeddesk.offer.imp-1')), findsNothing);
    expect(
      retention.events.where((e) => e.$2 == OfferEventType.dismissed),
      hasLength(1),
    );
  });

  group('offer card button', () {
    Future<void> pumpCard(
      WidgetTester tester,
      RetentionOffer offer,
      OfferPresenter presenter,
    ) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedDeskOfferCard(
            offer: offer,
            presenter: presenter,
            strings: FeedDeskStrings('tr'),
          ),
        ),
      ),
    );

    String label(WidgetTester tester) {
      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('feeddesk.offer.cta')),
      );
      return (button.child! as Text).data!;
    }

    testWidgets('direct offers show buy, then the store price', (tester) async {
      final price = Completer<String?>();
      final delegate = FakeOfferDelegate(price: price.future);
      await pumpCard(
        tester,
        directOffer,
        OfferPresenter(FakeRetentionApi(), delegate: delegate),
      );
      expect(label(tester), 'Satın al');
      price.complete('₺49,99');
      await tester.pumpAndSettle();
      expect(label(tester), '₺49,99 · Satın al');
      expect(delegate.priced.single.packageId, 'song_credit');
    });

    testWidgets('direct offers without a price keep the buy label', (
      tester,
    ) async {
      await pumpCard(
        tester,
        directOffer,
        OfferPresenter(
          FakeRetentionApi(),
          handler: (_) async => FeedDeskOfferResult.cancelled,
        ),
      );
      await tester.pumpAndSettle();
      expect(label(tester), 'Satın al');
    });

    testWidgets('paywall offers keep the view offer label', (tester) async {
      final delegate = FakeOfferDelegate(price: Future.value('₺49,99'));
      await pumpCard(
        tester,
        offer,
        OfferPresenter(FakeRetentionApi(), delegate: delegate),
      );
      await tester.pumpAndSettle();
      expect(label(tester), 'Teklifi gör');
      expect(delegate.priced, isEmpty);
    });
  });
}
