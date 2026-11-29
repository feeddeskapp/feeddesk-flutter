import 'package:flutter/foundation.dart';

import 'retention_api.dart';

enum FeedDeskOfferResult { purchased, cancelled, unavailable }

typedef FeedDeskOfferHandler =
    Future<FeedDeskOfferResult> Function(String offeringId);

typedef FeedDeskOfferResultListener =
    void Function(FeedDeskOffer offer, FeedDeskOfferResult result);

abstract class FeedDeskOfferDelegate {
  const FeedDeskOfferDelegate();

  const factory FeedDeskOfferDelegate.fromHandler(
    FeedDeskOfferHandler handler,
  ) = _HandlerOfferDelegate;

  Future<FeedDeskOfferResult> open(FeedDeskOffer offer);

  Future<String?> priceFor(FeedDeskOffer offer) async => null;
}

class _HandlerOfferDelegate extends FeedDeskOfferDelegate {
  const _HandlerOfferDelegate(this.handler);

  final FeedDeskOfferHandler handler;

  @override
  Future<FeedDeskOfferResult> open(FeedDeskOffer offer) =>
      handler(offer.offeringId);
}

class OfferPresenter {
  OfferPresenter(
    this.api, {
    FeedDeskOfferHandler? handler,
    FeedDeskOfferDelegate? delegate,
  }) : delegate =
           delegate ??
           (handler == null
               ? null
               : FeedDeskOfferDelegate.fromHandler(handler));

  final RetentionApi api;
  FeedDeskOfferDelegate? delegate;
  FeedDeskOfferResultListener? resultListener;
  final Set<String> _shown = {};
  final Set<String> _dismissed = {};
  final Set<String> _purchased = {};

  set handler(FeedDeskOfferHandler? handler) => delegate = handler == null
      ? null
      : FeedDeskOfferDelegate.fromHandler(handler);

  bool get hasHandler => delegate != null;

  bool isDismissed(String impressionId) => _dismissed.contains(impressionId);

  bool isPurchased(String impressionId) => _purchased.contains(impressionId);

  Future<void> shown(RetentionOffer offer) async {
    if (!_shown.add(offer.impressionId)) return;
    await _event(offer, OfferEventType.shown);
  }

  Future<String?> price(RetentionOffer offer) async {
    final delegate = this.delegate;
    if (!offer.isDirect || delegate == null) return null;
    try {
      final price = await delegate.priceFor(offer.target);
      return price == null || price.isEmpty ? null : price;
    } catch (error) {
      debugPrint('FeedDesk: offer price failed: $error');
      return null;
    }
  }

  Future<FeedDeskOfferResult> tap(RetentionOffer offer) async {
    final result = await _open(offer);
    _notifyResult(offer.target, result);
    return result;
  }

  Future<FeedDeskOfferResult> _open(RetentionOffer offer) async {
    final delegate = this.delegate;
    await _event(offer, OfferEventType.tapped);
    if (delegate == null) return FeedDeskOfferResult.unavailable;
    FeedDeskOfferResult result;
    try {
      result = await delegate.open(offer.target);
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

  void _notifyResult(FeedDeskOffer offer, FeedDeskOfferResult result) {
    final listener = resultListener;
    if (listener == null) return;
    try {
      listener(offer, result);
    } catch (error) {
      debugPrint('FeedDesk: offer result listener failed: $error');
    }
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
