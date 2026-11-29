import 'package:flutter/material.dart';

import '../../core/retention/offer_presenter.dart';
import '../../core/retention/retention_api.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import 'offer_card.dart';

class OfferView extends StatefulWidget {
  const OfferView({super.key, required this.offer});

  final RetentionOffer offer;

  @override
  State<OfferView> createState() => _OfferViewState();
}

class _OfferViewState extends State<OfferView> {
  OfferPresenter? _presenter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _presenter ??= FeedDeskSheetContext.of(context).client.offers;
  }

  @override
  void dispose() {
    final presenter = _presenter;
    if (presenter != null &&
        !presenter.isPurchased(widget.offer.impressionId)) {
      presenter.dismiss(widget.offer);
    }
    super.dispose();
  }

  void _decline(VoidCallback onClose) {
    _presenter?.dismiss(widget.offer);
    onClose();
  }

  @override
  Widget build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final s = sheet.strings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedDeskHeader(title: s.t('offer.badge')),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: [
              FeedDeskOfferCard(
                offer: widget.offer,
                presenter: sheet.client.offers,
                strings: s,
                onDismiss: () => _decline(sheet.onClose),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
