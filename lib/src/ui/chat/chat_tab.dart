import 'package:flutter/material.dart';

import '../../core/chat/chat_store.dart';
import '../../feeddesk_client.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import 'chat_thread_view.dart';

class ChatTab extends StatefulWidget {
  const ChatTab({super.key});

  @override
  State<ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<ChatTab> {
  FeedDeskClient? _client;

  ChatStore get store => _client!.chat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_client != null) return;
    final client = FeedDeskSheetContext.of(context).client;
    _client = client;
    client.realtime.acquire();
    store.refreshStatus();
  }

  @override
  void dispose() {
    _client?.realtime.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = FeedDeskSheetContext.of(context).strings;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final status = store.status;
        final online = status?.online ?? false;
        final scheme = Theme.of(context).colorScheme;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FeedDeskHeader(
              title: s.t('chat.title'),
              subtitle: status == null
                  ? null
                  : s.t(
                      online ? 'chat.subtitle.online' : 'chat.subtitle.offline',
                    ),
              leadingDot: status == null
                  ? null
                  : (online ? const Color(0xFF2E9E5B) : scheme.outline),
            ),
            if (status?.aiEnabled ?? false)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text(
                  s.t('chat.ai.notice'),
                  key: const ValueKey('feeddesk.chat.aiNotice'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            Expanded(child: ChatThreadView(thread: store.thread)),
          ],
        );
      },
    );
  }
}
