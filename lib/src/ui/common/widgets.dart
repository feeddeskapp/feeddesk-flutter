import 'package:flutter/material.dart';

import '../../core/navigation.dart';
import 'sheet_context.dart';

const feedDeskTabIcons = <FeedDeskTab, IconData>{
  FeedDeskTab.feedback: Icons.feedback_outlined,
  FeedDeskTab.board: Icons.how_to_vote_outlined,
  FeedDeskTab.roadmap: Icons.map_outlined,
  FeedDeskTab.changelog: Icons.campaign_outlined,
  FeedDeskTab.chat: Icons.forum_outlined,
};

class FeedDeskHeader extends StatelessWidget {
  const FeedDeskHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.leadingDot,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Color? leadingDot;

  @override
  Widget build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final s = sheet.strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (onBack != null)
            IconButton(
              key: const ValueKey('feeddesk.back'),
              tooltip: s.t('action.back'),
              icon: const BackButtonIcon(),
              onPressed: onBack,
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (leadingDot != null) ...[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: leadingDot,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: s.t('action.close'),
            icon: const Icon(Icons.close),
            onPressed: sheet.onClose,
          ),
        ],
      ),
    );
  }
}

class FeedDeskMessageState extends StatelessWidget {
  const FeedDeskMessageState({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String? title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 44, color: scheme.primary),
              const SizedBox(height: 12),
              if (title != null) ...[
                Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              if (actionLabel != null) ...[
                const SizedBox(height: 16),
                OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class FeedDeskErrorState extends StatelessWidget {
  const FeedDeskErrorState({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    return FeedDeskMessageState(
      icon: errorMessageKey(error) == 'error.offline'
          ? Icons.wifi_off_rounded
          : Icons.error_outline,
      message: s.t(errorMessageKey(error)),
      actionLabel: s.t('action.retry'),
      onAction: onRetry,
    );
  }
}

class FeedDeskLoading extends StatelessWidget {
  const FeedDeskLoading({super.key});

  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: CircularProgressIndicator(),
    ),
  );
}

class FeedDeskStatusChip extends StatelessWidget {
  const FeedDeskStatusChip({
    super.key,
    required this.label,
    required this.status,
  });

  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (background, foreground) = switch (status) {
      'planned' => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      'in_progress' ||
      'in_review' => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      'released' ||
      'closed' => (scheme.primaryContainer, scheme.onPrimaryContainer),
      _ => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

mixin FeedDeskBackHandler<T extends StatefulWidget> on State<T> {
  FeedDeskBackController? _back;

  bool handleBack();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final back = FeedDeskSheetContext.of(context).back;
    if (!identical(back, _back)) {
      _back?.remove(handleBack);
      _back = back..add(handleBack);
    }
  }

  @override
  void dispose() {
    _back?.remove(handleBack);
    super.dispose();
  }
}
