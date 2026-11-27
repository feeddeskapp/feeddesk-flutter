import 'package:flutter/material.dart';

import '../../core/navigation.dart';
import '../../core/push/inbox_models.dart';
import '../../feeddesk_client.dart';
import '../feeddesk_theme.dart';

class FeedDeskInboxBanner extends StatelessWidget {
  const FeedDeskInboxBanner({super.key, required this.client});

  final FeedDeskClient client;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<InboxItem?>(
      valueListenable: client.inbox.banner,
      builder: (context, item, _) {
        if (item == null) return const SizedBox.shrink();
        final media =
            MediaQuery.maybeOf(context) ??
            MediaQueryData.fromView(View.of(context));
        return Positioned(
          top: media.padding.top + 8,
          left: media.padding.left + 12,
          right: media.padding.right + 12,
          child: _BannerCard(
            key: ValueKey('feeddesk.inbox.${item.id}'),
            client: client,
            item: item,
            platformBrightness: media.platformBrightness,
          ),
        );
      },
    );
  }
}

class _BannerCard extends StatelessWidget {
  const _BannerCard({
    super.key,
    required this.client,
    required this.item,
    required this.platformBrightness,
  });

  final FeedDeskClient client;
  final InboxItem item;
  final Brightness platformBrightness;

  void _open() {
    final link = item.link;
    final route = link == null ? null : FeedDeskRoute.fromLink(link);
    client.inbox.markSeen([item.id]);
    if (route != null) client.open(route);
  }

  void _dismiss() => client.inbox.markSeen([item.id]);

  @override
  Widget build(BuildContext context) {
    final strings = client.strings;
    final brightness = FeedDeskThemeBuilder.brightnessFor(
      client.themeMode,
      platformBrightness,
    );
    final theme = FeedDeskThemeBuilder.build(client.brandColor, brightness);
    final scheme = theme.colorScheme;
    final icon = switch (item.kind) {
      'roadmap_released' => Icons.rocket_launch_outlined,
      'chat_reply' => Icons.forum_outlined,
      _ => Icons.mark_chat_unread_outlined,
    };
    return Directionality(
      textDirection: strings.isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Theme(
        data: theme,
        child: Dismissible(
          key: ValueKey('dismiss-${item.id}'),
          direction: DismissDirection.up,
          onDismissed: (_) => _dismiss(),
          child: Semantics(
            liveRegion: true,
            container: true,
            child: Material(
              elevation: 6,
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _open,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 4, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(icon, color: scheme.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ((item.title ?? '').isNotEmpty)
                              Text(
                                item.title!,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                            if ((item.body ?? '').isNotEmpty)
                              Text(
                                item.body!,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: Wrap(
                                spacing: 4,
                                children: [
                                  TextButton(
                                    key: const ValueKey(
                                      'feeddesk.inbox.dismiss',
                                    ),
                                    onPressed: _dismiss,
                                    child: Text(strings.t('inbox.dismiss')),
                                  ),
                                  FilledButton.tonal(
                                    key: const ValueKey('feeddesk.inbox.open'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 36),
                                    ),
                                    onPressed: _open,
                                    child: Text(strings.t('inbox.open')),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
