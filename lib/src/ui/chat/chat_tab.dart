import 'package:flutter/material.dart';

import '../../core/chat/chat_models.dart';
import '../../core/chat/chat_store.dart';
import '../../feeddesk_client.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feeddesk_theme.dart';
import 'chat_thread_view.dart';

class ChatTab extends StatefulWidget {
  const ChatTab({super.key, this.conversationId, this.compose = false});

  final String? conversationId;
  final bool compose;

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> with FeedDeskBackHandler {
  FeedDeskClient? _client;
  ChatThread? _thread;

  ChatStore get store => _client!.chat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_client != null) return;
    final client = FeedDeskSheetContext.of(context).client;
    _client = client;
    client.realtime.acquire();
    store.refreshStatus();
    store.refreshConversations();
    if (widget.conversationId != null) {
      _thread = store.thread(widget.conversationId);
    } else if (widget.compose) {
      _thread = store.thread(null);
    }
  }

  @override
  void dispose() {
    _client?.realtime.release();
    super.dispose();
  }

  @override
  bool handleBack() {
    if (_thread == null) return false;
    _closeThread();
    return true;
  }

  void _closeThread() {
    setState(() => _thread = null);
    store.refreshConversations();
  }

  void _open(Conversation conversation) =>
      setState(() => _thread = store.thread(conversation.id));

  void _startNew() => setState(() => _thread = store.thread(null));

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final status = store.status;
        final online = status?.online ?? false;
        final scheme = Theme.of(context).colorScheme;
        final header = FeedDeskHeader(
          title: s.t('chat.title'),
          subtitle: status == null
              ? null
              : s.t(online ? 'chat.subtitle.online' : 'chat.subtitle.offline'),
          leadingDot: status == null
              ? null
              : (online ? const Color(0xFF2E9E5B) : scheme.outline),
          onBack: _thread != null ? _closeThread : null,
        );
        final thread = _thread;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: thread != null
                  ? ChatThreadView(key: ObjectKey(thread), thread: thread)
                  : _list(context),
            ),
          ],
        );
      },
    );
  }

  Widget _list(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final conversations = store.conversations;
    if (conversations.isEmpty) {
      if (!store.loaded && store.error == null) return const FeedDeskLoading();
      if (store.error != null && !store.loaded) {
        return FeedDeskErrorState(
          error: store.error,
          onRetry: store.refreshConversations,
        );
      }
      return FeedDeskMessageState(
        icon: Icons.forum_outlined,
        title: s.t('chat.empty.title'),
        message: s.t('chat.empty.message'),
        actionLabel: s.t('chat.new'),
        onAction: _startNew,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: store.refreshConversations,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              itemCount: conversations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final conversation = conversations[index];
                final unread = conversation.unread > 0;
                return Material(
                  key: ValueKey('feeddesk.conversation.${conversation.id}'),
                  color: scheme.surfaceContainerHigh,
                  borderRadius: FeedDeskShape.of(context).circular(16),
                  child: InkWell(
                    borderRadius: FeedDeskShape.of(context).circular(16),
                    onTap: () => _open(conversation),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: scheme.primaryContainer,
                            foregroundColor: scheme.onPrimaryContainer,
                            child: const Icon(Icons.support_agent),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  conversation.subject ??
                                      conversation.lastMessagePreview ??
                                      s.t('chat.title'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: unread
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                  ),
                                ),
                                if (conversation.lastMessagePreview != null &&
                                    conversation.subject != null)
                                  Text(
                                    conversation.lastMessagePreview!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                if (conversation.isClosed)
                                  Text(
                                    s.t('status.closed'),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (conversation.lastMessageAt != null)
                                Text(
                                  formatDateTime(
                                    context,
                                    conversation.lastMessageAt!,
                                  ),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              if (unread) ...[
                                const SizedBox(height: 4),
                                Badge(label: Text('${conversation.unread}')),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: FilledButton.icon(
            key: const ValueKey('feeddesk.chat.new'),
            icon: const Icon(Icons.edit_outlined),
            label: Text(s.t('chat.new')),
            onPressed: _startNew,
          ),
        ),
      ],
    );
  }
}
