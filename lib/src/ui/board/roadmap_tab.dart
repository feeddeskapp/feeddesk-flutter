import 'package:flutter/material.dart';

import '../../core/board/board_models.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feeddesk_theme.dart';

class RoadmapTab extends StatefulWidget {
  const RoadmapTab({super.key, this.highlightId});

  final String? highlightId;

  @override
  State<RoadmapTab> createState() => _RoadmapTabState();
}

class _RoadmapTabState extends State<RoadmapTab> {
  List<RoadmapColumn>? _columns;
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
      final columns = await FeedDeskSheetContext.of(
        context,
      ).client.board.roadmap();
      if (mounted) setState(() => _columns = columns);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final columns = _columns;
    Widget body;
    if (columns == null) {
      body = _error == null
          ? const FeedDeskLoading()
          : FeedDeskErrorState(error: _error, onRetry: _load);
    } else if (columns.every((c) => c.items.isEmpty)) {
      body = FeedDeskMessageState(
        icon: Icons.map_outlined,
        message: s.t('roadmap.empty'),
      );
    } else {
      body = LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth * 0.82).clamp(220.0, 320.0);
          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: columns.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) => SizedBox(
              width: width,
              child: _RoadmapColumnView(
                column: columns[index],
                highlightId: widget.highlightId,
              ),
            ),
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedDeskHeader(title: s.t('roadmap.title')),
        Expanded(child: body),
      ],
    );
  }
}

class _RoadmapColumnView extends StatelessWidget {
  const _RoadmapColumnView({required this.column, this.highlightId});

  final RoadmapColumn column;
  final String? highlightId;

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: FeedDeskShape.of(context).circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                FeedDeskStatusChip(
                  label: s.t('roadmap.${column.status}'),
                  status: column.status,
                ),
                const Spacer(),
                Text(
                  '${column.items.length}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              itemCount: column.items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = column.items[index];
                final highlighted = item.id == highlightId;
                return Container(
                  key: ValueKey('feeddesk.roadmap.${item.id}'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: FeedDeskShape.of(context).circular(12),
                    border: Border.all(
                      color: highlighted
                          ? scheme.primary
                          : scheme.outlineVariant,
                      width: highlighted ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if ((item.description ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          item.description!,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        [
                          s.t('board.votes', {'count': item.voteCount}),
                          if (item.releasedAt != null)
                            formatDate(context, item.releasedAt),
                        ].join(' · '),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
