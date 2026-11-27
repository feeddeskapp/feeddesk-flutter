import 'package:flutter/material.dart';

import '../../core/board/board_models.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../markdown/markdown_view.dart';

class ChangelogTab extends StatefulWidget {
  const ChangelogTab({super.key, this.highlightId});

  final String? highlightId;

  @override
  State<ChangelogTab> createState() => _ChangelogTabState();
}

class _ChangelogTabState extends State<ChangelogTab> {
  List<ChangelogEntry>? _entries;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final entries = await FeedDeskSheetContext.of(
        context,
      ).client.board.changelog();
      if (mounted) setState(() => _entries = entries);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final s = sheet.strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = _entries;
    Widget body;
    if (entries == null) {
      body = _error == null
          ? const FeedDeskLoading()
          : FeedDeskErrorState(error: _error, onRetry: _load);
    } else if (entries.isEmpty) {
      body = FeedDeskMessageState(
        icon: Icons.campaign_outlined,
        message: s.t('changelog.empty'),
      );
    } else {
      final onLink = sheet.client.options.onOpenLink;
      body = ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        itemCount: entries.length,
        separatorBuilder: (_, _) => const Divider(height: 32),
        itemBuilder: (context, index) {
          final entry = entries[index];
          return Column(
            key: ValueKey('feeddesk.changelog.${entry.id}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if ((entry.version ?? '').isNotEmpty)
                    FeedDeskStatusChip(
                      label: s.t('changelog.version', {
                        'version': entry.version,
                      }),
                      status: 'released',
                    ),
                  if (entry.publishedAt != null)
                    Text(
                      formatDate(context, entry.publishedAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Semantics(
                header: true,
                child: Text(
                  entry.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FeedDeskMarkdown(entry.body, onLinkTap: onLink),
              if (entry.roadmapItems.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final item in entry.roadmapItems)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(
                          Icons.check_circle_outline,
                          size: 16,
                        ),
                        label: Text(item.title),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedDeskHeader(title: s.t('changelog.title')),
        Expanded(child: body),
      ],
    );
  }
}
