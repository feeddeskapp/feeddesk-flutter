import 'package:flutter/material.dart';

import '../core/navigation.dart';
import '../feeddesk.dart';
import '../feeddesk_client.dart';
import '../i18n/feeddesk_strings.dart';
import 'common/widgets.dart';

class FeedDeskSupportSection extends StatelessWidget {
  const FeedDeskSupportSection({
    super.key,
    this.tabs,
    this.title,
    this.showTitle = true,
    this.showDescriptions = true,
    this.client,
    this.contentPadding,
  });

  final List<FeedDeskTab>? tabs;
  final String? title;
  final bool showTitle;
  final bool showDescriptions;
  final FeedDeskClient? client;
  final EdgeInsetsGeometry? contentPadding;

  @override
  Widget build(BuildContext context) {
    final explicit = client;
    if (explicit != null) return _listen(explicit);
    return ValueListenableBuilder<FeedDeskClient?>(
      valueListenable: FeedDesk.clientListenable,
      builder: (context, client, _) =>
          client == null ? const SizedBox.shrink() : _listen(client),
    );
  }

  Widget _listen(FeedDeskClient client) => ListenableBuilder(
    listenable: Listenable.merge([client, client.chatUnreadCount]),
    builder: (context, _) => _section(context, client),
  );

  Widget _section(BuildContext context, FeedDeskClient client) {
    final rows = client.supportTabs(tabs);
    if (rows.isEmpty) return const SizedBox.shrink();
    final strings = client.strings;
    final unread = client.chatUnreadCount.value;
    return Directionality(
      textDirection: strings.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Column(
        key: const ValueKey('feeddesk.support'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showTitle) _header(context, title ?? strings.t('support.title')),
          for (final tab in rows)
            _SupportRow(
              tab: tab,
              strings: strings,
              unread: tab == FeedDeskTab.chat ? unread : 0,
              showDescription: showDescriptions,
              contentPadding: contentPadding,
              onTap: () => client.show(tab: tab, exclusive: true),
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context, String text) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          key: const ValueKey('feeddesk.support.title'),
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SupportRow extends StatelessWidget {
  const _SupportRow({
    required this.tab,
    required this.strings,
    required this.unread,
    required this.showDescription,
    required this.contentPadding,
    required this.onTap,
  });

  final FeedDeskTab tab;
  final FeedDeskStrings strings;
  final int unread;
  final bool showDescription;
  final EdgeInsetsGeometry? contentPadding;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final title = strings.t('tab.${tab.wireName}');
    final description = showDescription
        ? strings.t('support.${tab.wireName}.description')
        : null;
    final unreadLabel = unread > 0
        ? strings.t('a11y.unread', {'count': '$unread'})
        : null;
    return Semantics(
      container: true,
      button: true,
      label: title,
      hint: description,
      value: unreadLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: ListTile(
        key: ValueKey('feeddesk.support.${tab.wireName}'),
        contentPadding: contentPadding,
        leading: Icon(feedDeskTabIcons[tab]),
        title: Text(title),
        subtitle: description == null ? null : Text(description),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (unread > 0)
              Badge(
                key: const ValueKey('feeddesk.support.unread'),
                label: Text(unread > 99 ? '99+' : '$unread'),
              ),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
