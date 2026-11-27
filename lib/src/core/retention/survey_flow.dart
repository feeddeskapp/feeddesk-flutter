import 'package:flutter/foundation.dart';

import '../feedback_service.dart';
import '../models.dart';
import 'offer_presenter.dart';
import 'retention_api.dart';

enum SurveyStep {
  loading,
  reasons,
  submitting,
  offer,
  bugReport,
  featureRequest,
  thanks,
  error,
}

typedef FeedbackSubmitter = Future<void> Function(FeedbackDraft draft);

class SurveyFlow extends ChangeNotifier {
  SurveyFlow({
    required this.surveyId,
    required this.api,
    required this.offers,
    required this.submitFeedback,
    List<SurveyReason>? reasons,
  }) : _reasons = reasons ?? SurveyReason.values;

  final String surveyId;
  final RetentionApi api;
  final OfferPresenter offers;
  final FeedbackSubmitter submitFeedback;

  SurveyStep _step = SurveyStep.loading;
  List<SurveyReason> _reasons;
  SurveyReason? _selected;
  RetentionOffer? _offer;
  Object? _error;
  bool _busy = false;
  bool _offerUnavailable = false;
  SurveyStep _retryStep = SurveyStep.reasons;
  bool _disposed = false;

  SurveyStep get step => _step;
  List<SurveyReason> get reasons => _reasons;
  SurveyReason? get selected => _selected;
  RetentionOffer? get offer => _offer;
  Object? get error => _error;
  bool get busy => _busy;
  bool get offerUnavailable => _offerUnavailable;

  Future<void> start() async {
    if (_step != SurveyStep.loading) return;
    try {
      _reasons = await api.open(surveyId);
    } catch (_) {}
    _go(SurveyStep.reasons);
  }

  void select(SurveyReason reason) {
    if (_step != SurveyStep.reasons) return;
    _selected = reason;
    _notify();
  }

  Future<void> submit({String? text}) async {
    final reason = _selected;
    if (reason == null || _step != SurveyStep.reasons) return;
    _go(SurveyStep.submitting);
    try {
      final result = await api.answer(surveyId, reason, text: text);
      _offer = result.offer;
      _go(switch (result.next) {
        SurveyNext.offer => SurveyStep.offer,
        SurveyNext.bugReport => SurveyStep.bugReport,
        SurveyNext.featureRequest => SurveyStep.featureRequest,
        SurveyNext.thanks => SurveyStep.thanks,
      });
      final offer = _offer;
      if (_step == SurveyStep.offer && offer != null) await offers.shown(offer);
    } catch (error) {
      _fail(error, SurveyStep.reasons);
    }
  }

  Future<FeedDeskOfferResult> acceptOffer() async {
    final offer = _offer;
    if (offer == null || _step != SurveyStep.offer || _busy) {
      return FeedDeskOfferResult.unavailable;
    }
    _busy = true;
    _offerUnavailable = false;
    _notify();
    final result = await offers.tap(offer);
    _busy = false;
    if (result == FeedDeskOfferResult.purchased) {
      _go(SurveyStep.thanks);
    } else {
      _offerUnavailable = result == FeedDeskOfferResult.unavailable;
      _notify();
    }
    return result;
  }

  Future<void> declineOffer() async {
    final offer = _offer;
    if (offer == null || _step != SurveyStep.offer) return;
    _go(SurveyStep.thanks);
    await offers.dismiss(offer);
  }

  Future<void> submitBug(String message, {String? title}) =>
      _sendFeedback(FeedbackType.bug, message, title, SurveyStep.bugReport);

  Future<void> submitFeature(String message, {String? title}) => _sendFeedback(
    FeedbackType.feature,
    message,
    title,
    SurveyStep.featureRequest,
  );

  Future<void> _sendFeedback(
    FeedbackType type,
    String message,
    String? title,
    SurveyStep from,
  ) async {
    if (_step != from || _busy) return;
    if (message.trim().isEmpty) {
      _go(SurveyStep.thanks);
      return;
    }
    _busy = true;
    _notify();
    try {
      await submitFeedback(
        FeedbackDraft(type: type, message: message, title: title),
      );
      _busy = false;
      _go(SurveyStep.thanks);
    } catch (error) {
      _busy = false;
      _fail(error, from);
    }
  }

  void finish() => _go(SurveyStep.thanks);

  void retry() {
    if (_step != SurveyStep.error) return;
    _go(_retryStep);
  }

  void _fail(Object error, SurveyStep retryStep) {
    _error = error;
    _retryStep = retryStep;
    _go(SurveyStep.error);
  }

  void _go(SurveyStep step) {
    _step = step;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
