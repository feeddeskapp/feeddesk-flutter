import 'package:feeddesk_flutter/feeddesk_flutter.dart';
import 'package:feeddesk_flutter/src/core/feedback/my_feedback.dart';
import 'package:feeddesk_flutter/src/core/feedback_service.dart';
import 'package:feeddesk_flutter/src/core/navigation.dart';
import 'package:feeddesk_flutter/src/core/retention/retention_api.dart';
import 'package:feeddesk_flutter/src/core/retention/survey_flow.dart';
import 'package:feeddesk_flutter/src/feeddesk_client.dart'
    show FeedDeskPresenter;
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

class FakeRetentionApi implements RetentionApi {
  PendingSurvey? pendingSurvey;
  SurveyAnswerResult result = const SurveyAnswerResult(next: SurveyNext.thanks);
  Object? answerError;
  final List<String> opened = [];
  final List<(SurveyReason, String?)> answers = [];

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
}

({SurveyFlow flow, FakeRetentionApi api, List<FeedbackDraft> drafts}) build({
  SurveyAnswerResult? result,
}) {
  final api = FakeRetentionApi();
  if (result != null) api.result = result;
  final drafts = <FeedbackDraft>[];
  final flow = SurveyFlow(
    surveyId: 's-1',
    api: api,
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

    test('answer response parses next and feedback id', () {
      final parsed = SurveyAnswerResult.fromJson({
        'next': 'feature_request',
        'feedbackId': 'f-1',
      });
      expect(parsed.next, SurveyNext.featureRequest);
      expect(parsed.feedbackId, 'f-1');
      expect(
        SurveyAnswerResult.fromJson({'next': 'offer'}).next,
        SurveyNext.thanks,
      );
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

    test('survey deep link opens the survey', () async {
      expect(client.handleDeepLink(Uri.parse('feeddesk://survey/s-2')), isTrue);
      expect(presenter.routes.single.surveyId, 's-2');
    });

    test('offer links are ignored', () async {
      expect(
        client.handleNotification({
          'feeddesk': {
            'type': 'offer',
            'id': 'o-1',
            'offeringId': 'winback',
            'impressionId': 'imp-1',
          },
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
}
