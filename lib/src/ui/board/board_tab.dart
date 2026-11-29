import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/board/board_controller.dart';
import '../../core/board/board_models.dart';
import '../../core/feedback_service.dart';
import '../../core/models.dart';
import '../../i18n/feeddesk_strings.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feeddesk_theme.dart';

enum _BoardView { list, detail, compose }

class BoardTab extends StatefulWidget {
  const BoardTab({super.key, this.initialItemId, this.compose = false});

  final String? initialItemId;
  final bool compose;

  @override
  State<BoardTab> createState() => _BoardTabState();
}

class _BoardTabState extends State<BoardTab> with FeedDeskBackHandler {
  BoardController? _controller;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  _BoardView _view = _BoardView.list;
  String? _detailId;

  BoardController get controller => _controller!;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    if (widget.initialItemId != null) {
      _view = _BoardView.detail;
      _detailId = widget.initialItemId;
    } else if (widget.compose) {
      _view = _BoardView.compose;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final controller = BoardController(
      FeedDeskSheetContext.of(context).client.board,
    );
    _controller = controller;
    controller.refresh();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  bool handleBack() {
    if (_view == _BoardView.list) return false;
    setState(() => _view = _BoardView.list);
    return true;
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 240) controller.loadMore();
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => controller.setQuery(value),
    );
  }

  void _openDetail(BoardItem item) => setState(() {
    _detailId = item.id;
    _view = _BoardView.detail;
  });

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    return switch (_view) {
      _BoardView.detail => BoardDetailView(
        key: ValueKey('detail-$_detailId'),
        controller: controller,
        itemId: _detailId!,
        onBack: () => setState(() => _view = _BoardView.list),
      ),
      _BoardView.compose => BoardComposeView(
        onBack: () => setState(() => _view = _BoardView.list),
        onCreated: () {
          setState(() => _view = _BoardView.list);
          controller.refresh();
        },
      ),
      _BoardView.list => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FeedDeskHeader(
            title: s.t('board.title'),
            subtitle: s.t('board.subtitle'),
          ),
          _toolbar(context, s),
          Expanded(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => _list(context, s),
            ),
          ),
        ],
      ),
    };
  }

  Widget _toolbar(BuildContext context, FeedDeskStrings s) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('feeddesk.board.search'),
            controller: _search,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            onSubmitted: controller.setQuery,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search),
              hintText: s.t('board.search'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => Wrap(
                    spacing: 8,
                    children: [
                      for (final sort in BoardSort.values)
                        ChoiceChip(
                          key: ValueKey('feeddesk.board.sort.${sort.wireName}'),
                          label: Text(s.t('board.sort.${sort.wireName}')),
                          selected: controller.sort == sort,
                          onSelected: (_) => controller.setSort(sort),
                        ),
                    ],
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('feeddesk.board.new'),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                icon: const Icon(Icons.add),
                label: Text(s.t('board.new')),
                onPressed: () => setState(() => _view = _BoardView.compose),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext context, FeedDeskStrings s) {
    final items = controller.items;
    if (items.isEmpty) {
      if (controller.loading ||
          !controller.loaded && controller.error == null) {
        return const FeedDeskLoading();
      }
      if (controller.error != null) {
        return FeedDeskErrorState(
          error: controller.error,
          onRetry: controller.refresh,
        );
      }
      return FeedDeskMessageState(
        icon: Icons.lightbulb_outline,
        title: s.t('board.empty.title'),
        message: s.t('board.empty.message'),
        actionLabel: s.t('board.new'),
        onAction: () => setState(() => _view = _BoardView.compose),
      );
    }
    return RefreshIndicator(
      onRefresh: controller.refresh,
      child: ListView.separated(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        itemCount: items.length + (controller.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          if (index >= items.length) {
            return const Padding(
              padding: EdgeInsets.all(12),
              child: Center(
                child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            );
          }
          final item = items[index];
          return BoardItemCard(
            key: ValueKey('feeddesk.board.item.${item.id}'),
            item: item,
            busy: controller.isVoting(item.id),
            onVote: () => controller.toggleVote(item),
            onTap: () => _openDetail(item),
          );
        },
      ),
    );
  }
}

class BoardItemCard extends StatelessWidget {
  const BoardItemCard({
    super.key,
    required this.item,
    required this.busy,
    required this.onVote,
    required this.onTap,
  });

  final BoardItem item;
  final bool busy;
  final VoidCallback onVote;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: FeedDeskShape.of(context).circular(16),
      child: InkWell(
        borderRadius: FeedDeskShape.of(context).circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VoteButton(item: item, busy: busy, onPressed: onVote),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.description.isNotEmpty &&
                        item.description != item.title) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    BoardItemMeta(item: item, strings: s),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BoardItemMeta extends StatelessWidget {
  const BoardItemMeta({super.key, required this.item, required this.strings});

  final BoardItem item;
  final FeedDeskStrings strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final roadmapStatus = item.roadmapItem?.status;
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (roadmapStatus != null)
          FeedDeskStatusChip(
            label: strings.t('roadmap.$roadmapStatus'),
            status: roadmapStatus,
          )
        else
          FeedDeskStatusChip(
            label: strings.t('status.${item.status}'),
            status: item.status,
          ),
        if (item.mine)
          Text(
            strings.t('board.mine'),
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
          ),
        if (item.commentCount > 0)
          Text(
            strings.t('board.comments', {'count': item.commentCount}),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class VoteButton extends StatelessWidget {
  const VoteButton({
    super.key,
    required this.item,
    required this.busy,
    required this.onPressed,
  });

  final BoardItem item;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final scheme = Theme.of(context).colorScheme;
    final locked = item.voted && !item.canUnvote;
    final background = item.voted ? scheme.primary : scheme.surface;
    final foreground = item.voted ? scheme.onPrimary : scheme.onSurface;
    final label =
        '${s.t(item.voted ? 'board.voted' : 'board.vote')}, '
        '${s.t('board.votes', {'count': item.voteCount})}';
    return Semantics(
      button: true,
      toggled: item.voted,
      enabled: !locked,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: locked
            ? s.t('board.mine')
            : s.t(item.voted ? 'board.voted' : 'board.vote'),
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: FeedDeskShape.of(context).circular(12),
            side: BorderSide(
              color: item.voted ? scheme.primary : scheme.outlineVariant,
            ),
          ),
          child: InkWell(
            key: ValueKey('feeddesk.vote.${item.id}'),
            borderRadius: FeedDeskShape.of(context).circular(12),
            onTap: locked || busy ? null : onPressed,
            child: SizedBox(
              width: 52,
              height: 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.keyboard_arrow_up_rounded, color: foreground),
                  Text(
                    '${item.voteCount}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BoardDetailView extends StatefulWidget {
  const BoardDetailView({
    super.key,
    required this.controller,
    required this.itemId,
    required this.onBack,
  });

  final BoardController controller;
  final String itemId;
  final VoidCallback onBack;

  @override
  State<BoardDetailView> createState() => _BoardDetailViewState();
}

class _BoardDetailViewState extends State<BoardDetailView> {
  BoardItem? _item;
  Object? _error;
  bool _loading = true;
  bool _voting = false;

  @override
  void initState() {
    super.initState();
    _item = widget.controller.itemById(widget.itemId);
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final item = await widget.controller.api.item(widget.itemId);
      if (!mounted) return;
      setState(() => _item = item);
      widget.controller.upsert(item);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _vote() async {
    final item = _item;
    if (item == null) return;
    setState(() => _voting = true);
    await widget.controller.toggleVote(
      item,
      onChange: (next) {
        if (mounted) {
          setState(
            () => _item = item.copyWith(
              voteCount: next.voteCount,
              voted: next.voted,
            ),
          );
        }
      },
    );
    if (mounted) setState(() => _voting = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final item = _item;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget body;
    if (item == null) {
      body = _loading
          ? const FeedDeskLoading()
          : FeedDeskErrorState(error: _error, onRetry: _load);
    } else {
      final comments = item.comments ?? const <BoardComment>[];
      body = ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              VoteButton(item: item, busy: _voting, onPressed: _vote),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    BoardItemMeta(item: item, strings: s),
                  ],
                ),
              ),
            ],
          ),
          if (item.description.isNotEmpty) ...[
            const SizedBox(height: 16),
            SelectableText(item.description, style: theme.textTheme.bodyMedium),
          ],
          if (comments.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              s.t('board.comments', {'count': comments.length}),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final comment in comments)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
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
                        if (comment.authorName != null) comment.authorName!,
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
          title: item?.number != null ? '#${item!.number}' : s.t('board.title'),
          onBack: widget.onBack,
        ),
        Expanded(child: body),
      ],
    );
  }
}

class BoardComposeView extends StatefulWidget {
  const BoardComposeView({
    super.key,
    required this.onBack,
    required this.onCreated,
  });

  final VoidCallback onBack;
  final VoidCallback onCreated;

  @override
  State<BoardComposeView> createState() => _BoardComposeViewState();
}

class _BoardComposeViewState extends State<BoardComposeView> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  bool _sending = false;
  bool _showValidation = false;
  Object? _error;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending) return;
    if (_message.text.trim().isEmpty) {
      setState(() => _showValidation = true);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await FeedDeskSheetContext.of(context).client.feedback.submit(
        FeedbackDraft(
          type: FeedbackType.feature,
          message: _message.text,
          title: _title.text,
        ),
      );
      if (mounted) widget.onCreated();
    } catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = error;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FeedDeskHeader(title: s.t('board.new'), onBack: widget.onBack),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            children: [
              TextField(
                key: const ValueKey('feeddesk.board.compose.title'),
                controller: _title,
                maxLength: 200,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: s.t('form.title.label'),
                  hintText: s.t('form.title.placeholder'),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('feeddesk.board.compose.message'),
                controller: _message,
                minLines: 4,
                maxLines: 8,
                maxLength: 5000,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) {
                  if (_showValidation) setState(() => _showValidation = false);
                },
                decoration: InputDecoration(
                  labelText: s.t('form.message.label'),
                  hintText: s.t('form.message.placeholder.feature'),
                  alignLabelWithHint: true,
                  counterText: '',
                  errorText: _showValidation
                      ? s.t('form.message.required')
                      : null,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  s.t(errorMessageKey(_error)),
                  style: TextStyle(color: scheme.error),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('feeddesk.board.compose.send'),
                onPressed: _sending ? null : _submit,
                child: Text(s.t(_sending ? 'action.sending' : 'action.send')),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
