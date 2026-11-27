import 'package:flutter/material.dart';

import '../feeddesk.dart';
import '../feeddesk_client.dart';

class FeedDeskMarketingOptInTile extends StatefulWidget {
  const FeedDeskMarketingOptInTile({
    super.key,
    this.client,
    this.contentPadding,
    this.onChanged,
  });

  final FeedDeskClient? client;
  final EdgeInsetsGeometry? contentPadding;
  final ValueChanged<bool>? onChanged;

  @override
  State<FeedDeskMarketingOptInTile> createState() =>
      _FeedDeskMarketingOptInTileState();
}

class _FeedDeskMarketingOptInTileState
    extends State<FeedDeskMarketingOptInTile> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    (widget.client ?? FeedDesk.maybeClient)?.loadPreferences();
  }

  Future<void> _toggle(FeedDeskClient client, bool value) async {
    setState(() => _saving = true);
    final ok = await client.setMarketingOptIn(value);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) widget.onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client ?? FeedDesk.maybeClient;
    if (client == null) return const SizedBox.shrink();
    final strings = client.strings;
    return ValueListenableBuilder<bool?>(
      valueListenable: client.marketingOptIn,
      builder: (context, value, _) => SwitchListTile.adaptive(
        key: const ValueKey('feeddesk.marketing'),
        contentPadding: widget.contentPadding,
        title: Text(strings.t('marketing.title')),
        subtitle: Text(strings.t('marketing.description')),
        value: value ?? false,
        onChanged: _saving ? null : (next) => _toggle(client, next),
      ),
    );
  }
}
