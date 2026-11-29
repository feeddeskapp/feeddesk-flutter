import 'package:flutter/material.dart';

import '../../core/chat/chat_action.dart';
import '../../core/chat/chat_models.dart';
import '../../core/chat/chat_store.dart';
import '../../core/chat/message_timeline.dart';
import '../../core/push/inbox_controller.dart';
import '../../core/retention/offer_presenter.dart';
import '../../core/retention/retention_api.dart';
import '../../i18n/feeddesk_strings.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feeddesk_theme.dart';
import '../retention/offer_card.dart';
import '../screenshot.dart';

class ChatThreadView extends StatefulWidget {
  const ChatThreadView({super.key, required this.thread});

  final ChatThread thread;

  @override
  State<ChatThreadView> createState() => _ChatThreadViewState();
}

class _ChatThreadViewState extends State<ChatThreadView> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<FeedDeskAttachment> _attachments = [];
  bool _attachmentError = false;
  InboxController? _inbox;

  ChatThread get thread => widget.thread;

  @override
  void initState() {
    super.initState();
    thread.visible = true;
    _scroll.addListener(_onScroll);
    thread.addListener(_onThreadChanged);
    thread.load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _inbox = FeedDeskSheetContext.of(context).client.inbox;
    _forgetInbox();
  }

  void _forgetInbox() => _inbox?.forgetChats();

  void _onThreadChanged() {
    if (mounted) _forgetInbox();
  }

  @override
  void dispose() {
    thread.visible = false;
    thread.removeListener(_onThreadChanged);
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 200) thread.loadOlder();
  }

  Future<void> _send() async {
    final text = _input.text;
    final attachments = List.of(_attachments);
    if (text.trim().isEmpty && attachments.isEmpty) return;
    _input.clear();
    setState(() {
      _attachments.clear();
      _attachmentError = false;
    });
    final ok = await thread.send(text, attachments: attachments);
    if (!ok && attachments.isNotEmpty && mounted) {
      setState(() => _attachmentError = true);
    }
  }

  Future<void> _pick(Future<FeedDeskAttachment?> Function() source) async {
    final attachment = await source();
    if (attachment == null || !mounted) return;
    if (attachment.bytes.lengthInBytes > ScreenshotCapturer.maxBytes) {
      setState(() => _attachmentError = true);
      return;
    }
    setState(() {
      _attachments.add(attachment);
      _attachmentError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final s = sheet.strings;
    return ListenableBuilder(
      listenable: thread,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => FocusScope.of(context).unfocus(),
                child: _messages(context, s),
              ),
            ),
            if (thread.teamTyping)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Text(
                  thread.typingName != null
                      ? s.t('chat.typing', {'name': thread.typingName})
                      : s.t('chat.typingTeam'),
                  key: const ValueKey('feeddesk.chat.typing'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            _composer(context, s),
          ],
        );
      },
    );
  }

  Widget _messages(BuildContext context, FeedDeskStrings s) {
    final messages = thread.messages;
    if (messages.isEmpty) {
      if (thread.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (thread.error != null) {
        return Center(
          child: TextButton(
            onPressed: thread.load,
            child: Text(s.t('action.retry')),
          ),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            s.t('chat.empty.message'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final lastRead = thread.lastRead;
    final reversed = messages.reversed.toList();
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: reversed.length + (thread.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= reversed.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final message = reversed[index];
        final client = FeedDeskSheetContext.of(context).client;
        final tabs = client.availableTabs;
        final bubble = ChatBubble(
          key: ValueKey('feeddesk.message.${message.id}'),
          message: message,
          strings: s,
          showRead: identical(message, lastRead),
          offers: client.offers,
          onRetry: message.failed ? () => thread.retry(message) : null,
          actions: [
            for (final action in message.actions)
              if (tabs.contains(action.tab)) action,
          ],
          onAction: (action) => client.open(action.route),
        );
        if (!MessageTimeline.startsConversation(
          messages,
          messages.length - 1 - index,
        )) {
          return bubble;
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConversationDivider(
              key: ValueKey('feeddesk.chat.divider.${message.id}'),
              date: message.createdAt,
            ),
            bubble,
          ],
        );
      },
    );
  }

  Widget _composer(BuildContext context, FeedDeskStrings s) {
    final sheet = FeedDeskSheetContext.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final picker = sheet.client.attachmentPicker;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_attachmentError)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Text(
                s.t('chat.attachmentFailed'),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          if (_attachments.isNotEmpty)
            SizedBox(
              height: 72,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: _attachments.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => Stack(
                  children: [
                    ClipRRect(
                      borderRadius: FeedDeskShape.of(context).circular(8),
                      child: Image.memory(
                        _attachments[index].bytes,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                      ),
                    ),
                    PositionedDirectional(
                      top: 0,
                      end: 0,
                      child: InkWell(
                        onTap: () =>
                            setState(() => _attachments.removeAt(index)),
                        child: Semantics(
                          button: true,
                          label: s.t('screenshot.remove'),
                          child: const CircleAvatar(
                            radius: 10,
                            child: Icon(Icons.close, size: 12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ValueListenableBuilder<ScreenshotState>(
                valueListenable: sheet.screenshot,
                builder: (context, shot, _) {
                  final hasShot = shot.status == ScreenshotStatus.ready;
                  if (!hasShot && picker == null) {
                    return const SizedBox(width: 8);
                  }
                  return PopupMenuButton<String>(
                    key: const ValueKey('feeddesk.chat.attach'),
                    tooltip: s.t('chat.attach'),
                    icon: const Icon(Icons.attach_file),
                    onSelected: (value) {
                      if (value == 'screenshot') {
                        _pick(
                          () async => FeedDeskAttachment.screenshot(shot.png!),
                        );
                      } else if (picker != null) {
                        _pick(() => picker(context));
                      }
                    },
                    itemBuilder: (context) => [
                      if (hasShot)
                        PopupMenuItem(
                          value: 'screenshot',
                          child: ListTile(
                            leading: const Icon(Icons.screenshot_outlined),
                            title: Text(s.t('screenshot.add')),
                          ),
                        ),
                      if (picker != null)
                        PopupMenuItem(
                          value: 'picker',
                          child: ListTile(
                            leading: const Icon(Icons.image_outlined),
                            title: Text(s.t('chat.attach')),
                          ),
                        ),
                    ],
                  );
                },
              ),
              Expanded(
                child: TextField(
                  key: const ValueKey('feeddesk.chat.input'),
                  controller: _input,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 5000,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => thread.userTyping(),
                  decoration: InputDecoration(
                    isDense: true,
                    counterText: '',
                    hintText: s.t('chat.placeholder'),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                key: const ValueKey('feeddesk.chat.send'),
                tooltip: s.t('action.send'),
                icon: const Icon(Icons.send_rounded),
                onPressed: _send,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ConversationDivider extends StatelessWidget {
  const ConversationDivider({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final line = Expanded(
      child: Divider(height: 1, color: scheme.outlineVariant),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              formatDate(context, date),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}

class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.strings,
    this.showRead = false,
    this.onRetry,
    this.offers,
    this.actions = const [],
    this.onAction,
  });

  final OfferPresenter? offers;
  final List<ChatAction> actions;
  final ValueChanged<ChatAction>? onAction;
  final ChatMessage message;
  final FeedDeskStrings strings;
  final bool showRead;
  final VoidCallback? onRetry;

  static String? systemText(ChatMessage message, FeedDeskStrings s) {
    switch (message.systemEvent) {
      case 'converted':
        final type = message.payload['type'] == 'bug' ? 'bug' : 'feature';
        return s.t('chat.converted.$type');
      case 'closed':
        return s.t('chat.closed');
      case 'reopened':
        return s.t('chat.reopened');
    }
    return message.body;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (message.isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 24),
        child: Text(
          systemText(message, strings) ?? '',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    final offer = message.kind == 'offer'
        ? RetentionOffer.fromJson(message.payload)
        : null;
    final offers = this.offers;
    if (offer != null && offers != null) {
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(0, 6, 40, 6),
        child: FeedDeskOfferCard(
          offer: offer,
          presenter: offers,
          strings: strings,
        ),
      );
    }
    final mine = message.isMine;
    final shape = FeedDeskShape.of(context);
    final background = mine ? scheme.primary : scheme.surfaceContainerHigh;
    final foreground = mine ? scheme.onPrimary : scheme.onSurface;
    final meta = <String>[
      if (!mine) message.senderName ?? strings.t('chat.team'),
      if (!message.isLocal) formatDateTime(context, message.createdAt),
    ].join(' · ');
    final hasContent =
        (message.body ?? '').isNotEmpty ||
        message.attachments.isNotEmpty ||
        message.localAttachments.isNotEmpty ||
        actions.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (hasContent)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.75,
              ),
              child: Opacity(
                opacity: message.pending ? 0.6 : 1,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: background,
                    borderRadius: BorderRadiusDirectional.only(
                      topStart: shape.radius(16),
                      topEnd: shape.radius(16),
                      bottomStart: shape.radius(mine ? 16 : 4),
                      bottomEnd: shape.radius(mine ? 4 : 16),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final attachment in message.localAttachments)
                        _image(
                          context,
                          Image.memory(attachment.bytes, fit: BoxFit.cover),
                        ),
                      for (final attachment in message.attachments)
                        if (attachment.isImage && attachment.url != null)
                          _image(
                            context,
                            Image.network(
                              attachment.url!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(
                                Icons.broken_image_outlined,
                                color: foreground,
                              ),
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.insert_drive_file_outlined,
                                color: foreground,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  attachment.fileName ?? attachment.id,
                                  style: TextStyle(color: foreground),
                                ),
                              ),
                            ],
                          ),
                      if ((message.body ?? '').isNotEmpty)
                        SelectableText(
                          message.body!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: foreground,
                          ),
                        ),
                      for (final action in actions)
                        _actionButton(context, action, foreground),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 2),
          if (message.failed)
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: scheme.error,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.error_outline, size: 16),
              label: Text(strings.t('action.retry')),
              onPressed: onRetry,
            )
          else
            Text(
              [
                if (meta.isNotEmpty) meta,
                if (showRead) strings.t('chat.read'),
              ].join(' · '),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _actionButton(
    BuildContext context,
    ChatAction action,
    Color foreground,
  ) => Padding(
    padding: EdgeInsets.only(
      top: (message.body ?? '').isNotEmpty || action != actions.first ? 8 : 0,
    ),
    child: OutlinedButton.icon(
      key: ValueKey(
        'feeddesk.chat.action.${message.id}.${action.target.wireName}',
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: foreground,
        side: BorderSide(color: foreground.withValues(alpha: 0.4)),
        visualDensity: VisualDensity.compact,
      ),
      icon: Icon(feedDeskTabIcons[action.tab], size: 18),
      label: Text(strings.t(action.labelKey)),
      onPressed: onAction == null ? null : () => onAction!(action),
    ),
  );

  Widget _image(BuildContext context, Widget image) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: ClipRRect(
      borderRadius: FeedDeskShape.of(context).circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220, minWidth: 80),
        child: image,
      ),
    ),
  );
}
