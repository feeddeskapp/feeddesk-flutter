import 'package:flutter/material.dart';

import '../../core/feedback/my_feedback.dart';
import '../../i18n/feeddesk_strings.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feeddesk_theme.dart';

class MyFeedbackView extends StatefulWidget {
  const MyFeedbackView({super.key, this.initialId, required this.onBack});

  final String? initialId;
  final VoidCallback onBack;

  @override
  State<MyFeedbackView> createState() => _MyFeedbackViewState();
}

class _MyFeedbackViewState extends State<MyFeedbackView>
    with FeedDeskBackHandler {
  List<MyFeedbackItem>? _items;
  Object? _error;
  String? _detailId;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _detailId = widget.initialId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  bool handleBack() {
    if (_detailId != null) {
      setState(() => _detailId = null);
      return true;
    }
    widget.onBack();
    return true;
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await FeedDeskSheetContext.of(
        context,
      ).client.myFeedback.list();
      if (mounted) setState(() => _items = items);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final detail = _detailId;
    if (detail != null) {
      return MyFeedbackDetailView(
        key: ValueKey(detail),
        feedbackId: detail,
        onBack: () => setState(() => _detailId = null),
      );
    }
    final items = _items;
    Widget body;
    if (items == null) {
      body = _error == null
          ? const FeedDeskLoading()
          : FeedDeskErrorState(error: _error, onRetry: _load);
    } else if (items.isEmpty) {
      body = FeedDeskMessageState(
        icon: Icons.inbox_outlined,
        message: s.t('myFeedback.empty'),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _tile(context, s, items[index]),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedDeskHeader(title: s.t('myFeedback.title'), onBack: widget.onBack),
        Expanded(child: body),
      ],
    );
  }

  Widget _tile(BuildContext context, FeedDeskStrings s, MyFeedbackItem item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      key: ValueKey('feeddesk.myfeedback.${item.id}'),
      color: scheme.surfaceContainerHigh,
      borderRadius: FeedDeskShape.of(context).circular(16),
      child: InkWell(
        borderRadius: FeedDeskShape.of(context).circular(16),
        onTap: () => setState(() => _detailId = item.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        if (item.number != null) '#${item.number}',
                        s.t('type.${item.type}.title'),
                      ].join(' · '),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  FeedDeskStatusChip(
                    label: s.t('status.${item.status}'),
                    status: item.status,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                item.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                [
                  formatDate(context, item.createdAt),
                  if (item.replyCount > 0)
                    s.t('myFeedback.replies', {'count': item.replyCount}),
                ].where((e) => e.isNotEmpty).join(' · '),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: item.replyCount > 0
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MyFeedbackDetailView extends StatefulWidget {
  const MyFeedbackDetailView({
    super.key,
    required this.feedbackId,
    required this.onBack,
  });

  final String feedbackId;
  final VoidCallback onBack;

  @override
  State<MyFeedbackDetailView> createState() => _MyFeedbackDetailViewState();
}

class _MyFeedbackDetailViewState extends State<MyFeedbackDetailView> {
  MyFeedbackItem? _item;
  Object? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final item = await FeedDeskSheetContext.of(
        context,
      ).client.myFeedback.item(widget.feedbackId);
      if (mounted) setState(() => _item = item);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = _item;
    Widget body;
    if (item == null) {
      body = _error == null
          ? const FeedDeskLoading()
          : FeedDeskErrorState(error: _error, onRetry: _load);
    } else {
      final roadmap = item.roadmapItem;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FeedDeskStatusChip(
                label: s.t('status.${item.status}'),
                status: item.status,
              ),
              if (roadmap?.status != null)
                FeedDeskStatusChip(
                  label: s.t('roadmap.${roadmap!.status}'),
                  status: roadmap.status!,
                ),
              Text(
                formatDate(context, item.createdAt),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.displayTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if ((item.message ?? '').isNotEmpty &&
              item.message != item.displayTitle) ...[
            const SizedBox(height: 8),
            SelectableText(item.message!, style: theme.textTheme.bodyMedium),
          ],
          for (final comment in item.comments) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: comment.fromTeam
                    ? scheme.primaryContainer.withValues(alpha: 0.5)
                    : scheme.surfaceContainerHigh,
                borderRadius: FeedDeskShape.of(context).circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (comment.fromTeam) s.t('board.teamReply'),
                      ?comment.authorName,
                      if (comment.createdAt != null)
                        formatDate(context, comment.createdAt),
                    ].join(' · '),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: comment.fromTeam
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    comment.body,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedDeskHeader(
          title: item?.number != null
              ? '#${item!.number}'
              : s.t('myFeedback.title'),
          onBack: widget.onBack,
        ),
        Expanded(child: body),
      ],
    );
  }
}
