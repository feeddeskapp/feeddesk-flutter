import 'package:flutter/foundation.dart';

import 'retention_api.dart';

enum FeedDeskOfferResult { purchased, cancelled, unavailable }

typedef FeedDeskOfferHandler =
    Future<FeedDeskOfferResult> Function(String offeringId);

class OfferPresenter {
  OfferPresenter(this.api, {this.handler});

  final RetentionApi api;
  FeedDeskOfferHandler? handler;
  final Set<String> _shown = {};
  final Set<String> _dismissed = {};
  final Set<String> _purchased = {};

  bool get hasHandler => handler != null;

  bool isDismissed(String impressionId) => _dismissed.contains(impressionId);

  bool isPurchased(String impressionId) => _purchased.contains(impressionId);

  Future<void> shown(RetentionOffer offer) async {
    if (!_shown.add(offer.impressionId)) return;
    await _event(offer, OfferEventType.shown);
  }

  Future<FeedDeskOfferResult> tap(RetentionOffer offer) async {
    final handler = this.handler;
    await _event(offer, OfferEventType.tapped);
    if (handler == null) return FeedDeskOfferResult.unavailable;
    FeedDeskOfferResult result;
    try {
      result = await handler(offer.offeringId);
    } catch (error) {
      debugPrint('FeedDesk: offer handler failed: $error');
      return FeedDeskOfferResult.unavailable;
    }
    if (result == FeedDeskOfferResult.purchased) {
      _purchased.add(offer.impressionId);
      await _event(offer, OfferEventType.purchased);
    }
    return result;
  }

  Future<void> dismiss(RetentionOffer offer) async {
    if (!_dismissed.add(offer.impressionId)) return;
    await _event(offer, OfferEventType.dismissed);
  }

  Future<void> _event(RetentionOffer offer, OfferEventType type) async {
    try {
      await api.offerEvent(offer.impressionId, type);
    } catch (error) {
      debugPrint('FeedDesk: offer event ${type.name} failed: $error');
    }
  }
}
