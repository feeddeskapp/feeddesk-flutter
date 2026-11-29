import 'package:flutter/material.dart';

import '../../core/retention/offer_presenter.dart';
import '../../core/retention/retention_api.dart';
import '../../i18n/feeddesk_strings.dart';
import '../feeddesk_theme.dart';

class FeedDeskOfferCard extends StatefulWidget {
  const FeedDeskOfferCard({
    super.key,
    required this.offer,
    required this.presenter,
    required this.strings,
    this.onAccept,
    this.onDismiss,
    this.busy = false,
    this.unavailable = false,
  });

  final RetentionOffer offer;
  final OfferPresenter presenter;
  final FeedDeskStrings strings;
  final Future<FeedDeskOfferResult> Function()? onAccept;
  final VoidCallback? onDismiss;
  final bool busy;
  final bool unavailable;

  @override
  State<FeedDeskOfferCard> createState() => _FeedDeskOfferCardState();
}

class _FeedDeskOfferCardState extends State<FeedDeskOfferCard> {
  bool _busy = false;
  bool _unavailable = false;
  String? _price;

  @override
  void initState() {
    super.initState();
    if (widget.onAccept == null &&
        !widget.presenter.isDismissed(widget.offer.impressionId)) {
      widget.presenter.shown(widget.offer);
    }
    _loadPrice();
  }

  @override
  void didUpdateWidget(FeedDeskOfferCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offer.impressionId != widget.offer.impressionId) {
      _price = null;
      _loadPrice();
    }
  }

  Future<void> _loadPrice() async {
    final offer = widget.offer;
    if (!offer.isDirect) return;
    final price = await widget.presenter.price(offer);
    if (!mounted || price == null) return;
    if (widget.offer.impressionId != offer.impressionId) return;
    setState(() => _price = price);
  }

  String _ctaLabel(FeedDeskStrings s) {
    if (!widget.offer.isDirect) return s.t('offer.cta');
    final price = _price;
    if (price == null) return s.t('offer.buy');
    return s.t('offer.buyPrice', {'price': price});
  }

  Future<void> _accept() async {
    final external = widget.onAccept;
    if (external != null) {
      await external();
      return;
    }
    setState(() {
      _busy = true;
      _unavailable = false;
    });
    final result = await widget.presenter.tap(widget.offer);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _unavailable = result == FeedDeskOfferResult.unavailable;
    });
  }

  void _dismiss() {
    final external = widget.onDismiss;
    if (external != null) {
      external();
      return;
    }
    widget.presenter.dismiss(widget.offer);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final offer = widget.offer;
    final dismissed =
        widget.onDismiss == null &&
        widget.presenter.isDismissed(offer.impressionId);
    final purchased = widget.presenter.isPurchased(offer.impressionId);
    final busy = widget.busy || _busy;
    final unavailable = widget.unavailable || _unavailable;
    return Semantics(
      container: true,
      child: Container(
        key: ValueKey('feeddesk.offer.${offer.impressionId}'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.tertiary.withValues(alpha: 0.12),
          borderRadius: FeedDeskShape.of(context).circular(18),
          border: Border.all(color: scheme.tertiary.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: scheme.tertiary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  s.t('offer.badge'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onTertiary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if ((offer.title ?? '').isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                offer.title!,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if ((offer.message ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(offer.message!, style: theme.textTheme.bodyMedium),
            ],
            if (unavailable) ...[
              const SizedBox(height: 8),
              Text(
                s.t('offer.unavailable'),
                key: const ValueKey('feeddesk.offer.unavailable'),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
            if (!dismissed && !purchased) ...[
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('feeddesk.offer.cta'),
                onPressed: busy ? null : _accept,
                child: busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_ctaLabel(s)),
              ),
              TextButton(
                key: const ValueKey('feeddesk.offer.dismiss'),
                onPressed: busy ? null : _dismiss,
                child: Text(s.t('offer.dismiss')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
