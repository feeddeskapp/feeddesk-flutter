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
  offer('offer'),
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

enum OfferEventType { shown, tapped, dismissed, purchased }

enum FeedDeskOfferPurchaseMode {
  paywall('paywall'),
  direct('direct');

  const FeedDeskOfferPurchaseMode(this.wireName);

  final String wireName;

  static FeedDeskOfferPurchaseMode fromWire(Object? value) {
    for (final mode in values) {
      if (mode.wireName == value) return mode;
    }
    return FeedDeskOfferPurchaseMode.paywall;
  }
}

class FeedDeskOffer {
  const FeedDeskOffer({
    required this.offeringId,
    this.purchaseMode = FeedDeskOfferPurchaseMode.paywall,
    this.packageId,
    this.offerId,
  });

  final String offeringId;
  final FeedDeskOfferPurchaseMode purchaseMode;
  final String? packageId;
  final String? offerId;

  bool get isDirect => purchaseMode == FeedDeskOfferPurchaseMode.direct;
}

class RetentionOffer {
  const RetentionOffer({
    required this.impressionId,
    required this.offeringId,
    this.offerId,
    this.title,
    this.message,
    this.purchaseMode = FeedDeskOfferPurchaseMode.paywall,
    this.packageId,
  });

  final String impressionId;
  final String offeringId;
  final String? offerId;
  final String? title;
  final String? message;
  final FeedDeskOfferPurchaseMode purchaseMode;
  final String? packageId;

  bool get isDirect => purchaseMode == FeedDeskOfferPurchaseMode.direct;

  FeedDeskOffer get target => FeedDeskOffer(
    offeringId: offeringId,
    purchaseMode: purchaseMode,
    packageId: packageId,
    offerId: offerId,
  );

  static RetentionOffer? fromJson(Object? value) {
    final json = asMapOrNull(value);
    if (json == null) return null;
    final impressionId = asString(json['impressionId']);
    final offeringId = asString(json['offeringId']);
    if (impressionId == null || offeringId == null) return null;
    return RetentionOffer(
      impressionId: impressionId,
      offeringId: offeringId,
      offerId: asString(json['offerId']),
      title: asString(json['title']),
      message: asString(json['message']),
      purchaseMode: FeedDeskOfferPurchaseMode.fromWire(json['purchaseMode']),
      packageId: _nonEmpty(asString(json['packageId'])),
    );
  }

  static String? _nonEmpty(String? value) =>
      value == null || value.isEmpty ? null : value;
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
  const SurveyAnswerResult({required this.next, this.offer, this.feedbackId});

  final SurveyNext next;
  final RetentionOffer? offer;
  final String? feedbackId;

  factory SurveyAnswerResult.fromJson(Map<String, Object?> json) {
    final offer = RetentionOffer.fromJson(json['offer']);
    final next = SurveyNext.fromWire(json['next']);
    return SurveyAnswerResult(
      next: next == SurveyNext.offer && offer == null
          ? SurveyNext.thanks
          : next,
      offer: offer,
      feedbackId: asString(json['feedbackId']),
    );
  }
}

abstract interface class RetentionApi {
  Future<PendingSurvey?> pending();

  Future<List<SurveyReason>> open(String surveyId);

  Future<SurveyAnswerResult> answer(
    String surveyId,
    SurveyReason reason, {
    String? text,
  });

  Future<void> offerEvent(String impressionId, OfferEventType type);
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

  @override
  Future<void> offerEvent(String impressionId, OfferEventType type) async {
    await _call(
      'POST',
      '/offers/${_id(impressionId)}/event',
      body: {'type': type.name},
    );
  }
}
