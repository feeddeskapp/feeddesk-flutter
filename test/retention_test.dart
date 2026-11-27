import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/feedback/my_feedback.dart';
import 'package:feeddesk_flutter/src/core/feedback_service.dart';
import 'package:feeddesk_flutter/src/core/navigation.dart';
import 'package:feeddesk_flutter/src/core/retention/offer_presenter.dart';
import 'package:feeddesk_flutter/src/core/retention/retention_api.dart';
import 'package:feeddesk_flutter/src/core/retention/survey_flow.dart';
import 'package:feeddesk_flutter/src/feeddesk_client.dart'
    show FeedDeskPresenter;
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

const offer = RetentionOffer(
  impressionId: 'imp-1',
  offeringId: 'winback',
  offerId: 'o-1',
  title: 'Size özel %50',
  message: '3 ay boyunca yarı fiyat',
);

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

  group('OfferPresenter', () {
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
  });

  group('client survey trigger', () {
    late FakeRetentionApi retention;
    late FeedDeskClient client;
    late RecordingPresenter presenter;
    late FakeBackend backend;

    setUp(() {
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
        engagementApi: FakeEngagementApi(),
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

    test('identify locale follows the effective SDK language', () async {
      client.setLanguage('de-AT');
      client.identify('user-2');
      await client.session.token();
      expect(client.effectiveLocale, 'de');
      expect(backend.requests.last.json['locale'], 'de');
    });
  });
}
