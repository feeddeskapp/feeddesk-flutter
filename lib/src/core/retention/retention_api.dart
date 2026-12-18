import '../api_client.dart';
import '../json.dart';
import '../session.dart';

enum SurveyReason {
  tooExpensive('too_expensive'),
  notUsing('not_using'),
  missingFeature('missing_feature'),
  technicalIssue('technical_issue'),
  other('other');

  const SurveyReason(this.wireName);

  final String wireName;

  static SurveyReason? fromWire(Object? value) {
    for (final reason in values) {
      if (reason.wireName == value) return reason;
    }
    return null;
  }
}

enum SurveyNext {
  bugReport('bug_report'),
  featureRequest('feature_request'),
  thanks('thanks');

  const SurveyNext(this.wireName);

  final String wireName;

  static SurveyNext fromWire(Object? value) {
    for (final next in values) {
      if (next.wireName == value) return next;
    }
    return SurveyNext.thanks;
  }
}

class PendingSurvey {
  const PendingSurvey({required this.id, required this.reasons, this.sentAt});

  final String id;
  final List<SurveyReason> reasons;
  final DateTime? sentAt;

  static List<SurveyReason> parseReasons(Object? value) {
    final parsed = value is List
        ? value.map(SurveyReason.fromWire).whereType<SurveyReason>().toList()
        : <SurveyReason>[];
    return parsed.isEmpty ? SurveyReason.values : parsed;
  }

  static PendingSurvey? fromJson(Object? value) {
    final json = asMapOrNull(value);
    final id = json == null ? null : asString(json['id']);
    if (json == null || id == null) return null;
    return PendingSurvey(
      id: id,
      reasons: parseReasons(json['reasons']),
      sentAt: asDate(json['sentAt']),
    );
  }
}

class SurveyAnswerResult {
  const SurveyAnswerResult({required this.next, this.feedbackId});

  final SurveyNext next;
  final String? feedbackId;

  factory SurveyAnswerResult.fromJson(Map<String, Object?> json) =>
      SurveyAnswerResult(
        next: SurveyNext.fromWire(json['next']),
        feedbackId: asString(json['feedbackId']),
      );
}

abstract interface class RetentionApi {
  Future<PendingSurvey?> pending();

  Future<List<SurveyReason>> open(String surveyId);

  Future<SurveyAnswerResult> answer(
    String surveyId,
    SurveyReason reason, {
    String? text,
  });
}

class RestRetentionApi implements RetentionApi {
  RestRetentionApi({required this.api, required this.session});

  final FeedDeskApiClient api;
  final SessionManager session;

  Future<Map<String, Object?>> _call(
    String method,
    String path, {
    Map<String, Object?>? body,
  }) => session.authorized(
    (token) => api.request(method, path, token: token, body: body),
  );

  static String _id(String id) => Uri.encodeComponent(id);

  @override
  Future<PendingSurvey?> pending() async => PendingSurvey.fromJson(
    (await _call('GET', '/surveys/pending'))['survey'],
  );

  @override
  Future<List<SurveyReason>> open(String surveyId) async {
    final json = await _call('POST', '/surveys/${_id(surveyId)}/open');
    return PendingSurvey.parseReasons(json['reasons']);
  }

  @override
  Future<SurveyAnswerResult> answer(
    String surveyId,
    SurveyReason reason, {
    String? text,
  }) async {
    final trimmed = text?.trim();
    return SurveyAnswerResult.fromJson(
      await _call(
        'POST',
        '/surveys/${_id(surveyId)}/answer',
        body: {
          'reason': reason.wireName,
          if (trimmed != null && trimmed.isNotEmpty) 'text': trimmed,
        },
      ),
    );
  }
}
