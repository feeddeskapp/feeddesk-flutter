import 'package:flutter/material.dart';

import '../../core/chat/chat_action.dart';
import '../../core/chat/chat_models.dart';
import '../../core/chat/chat_store.dart';
import '../../core/chat/message_timeline.dart';
import '../../core/push/inbox_controller.dart';
import '../../i18n/feeddesk_strings.dart';
import '../common/sheet_context.dart';
import '../common/widgets.dart';
import '../feeddesk_theme.dart';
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
  bool _handoffError = false;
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

  Future<void> _handoff() async {
    setState(() => _handoffError = false);
    final ok = await thread.handoff();
    if (!ok && mounted) setState(() => _handoffError = true);
  }

  static const _maxAttachments = 5;

  int get _remainingSlots => _maxAttachments - _attachments.length;

  Future<void> _pick(Future<List<FeedDeskAttachment>> Function() source) async {
    final List<FeedDeskAttachment> picked;
    try {
      picked = await source();
    } catch (_) {
      if (mounted) setState(() => _attachmentError = true);
      return;
    }
    if (picked.isEmpty || !mounted) return;
    final accepted = picked.where((a) => a.isAccepted).take(_remainingSlots);
    setState(() {
      _attachments.addAll(accepted);
      _attachmentError = accepted.length != picked.length;
    });
  }

  Future<void> _showAttachmentOptions(
    BuildContext context,
    FeedDeskStrings s,
    ScreenshotState shot,
  ) async {
    final sheet = FeedDeskSheetContext.of(context);
    final media = sheet.client.mediaPicker;
    final custom = sheet.client.attachmentPicker;
    final choice = await showModalBottomSheet<_AttachmentChoice>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (shot.status == ScreenshotStatus.ready)
              _option(
                _AttachmentChoice.screenshot,
                Icons.screenshot_outlined,
                s.t('screenshot.add'),
              ),
            if (media != null) ...[
              _option(
                _AttachmentChoice.photo,
                Icons.photo_library_outlined,
                s.t('chat.attachPhoto'),
              ),
              _option(
                _AttachmentChoice.pdf,
                Icons.picture_as_pdf_outlined,
                s.t('chat.attachPdf'),
              ),
            ],
            if (custom != null)
              _option(
                _AttachmentChoice.custom,
                Icons.attach_file,
                s.t('chat.attach'),
              ),
            _option(
              _AttachmentChoice.cancel,
              Icons.close,
              s.t('action.cancel'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case _AttachmentChoice.screenshot:
        final png = shot.png;
        if (png != null) {
          _pick(() async => [FeedDeskAttachment.screenshot(png)]);
        }
      case _AttachmentChoice.photo:
        _pick(() => media!.pickImages(context, limit: _remainingSlots));
      case _AttachmentChoice.pdf:
        _pick(() async {
          final pdf = await media!.pickPdf(context);
          return pdf == null ? const [] : [pdf];
        });
      case _AttachmentChoice.custom:
        _pick(() async {
          final picked = await custom!(context);
          return picked == null ? const [] : [picked];
        });
      case _AttachmentChoice.cancel:
      case null:
        break;
    }
  }

  Widget _option(_AttachmentChoice value, IconData icon, String label) =>
      Builder(
        builder: (context) => ListTile(
          key: ValueKey('feeddesk.chat.attach.${value.name}'),
          leading: Icon(icon),
          title: Text(label),
          onTap: () => Navigator.of(context).pop(value),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sheet = FeedDeskSheetContext.of(context);
    final s = sheet.strings;
    return ListenableBuilder(
      listenable: Listenable.merge([thread, thread.store]),
      builder: (context, _) {
        final typingName =
            thread.typingName ??
            (thread.typingFromAi
                ? thread.store.status?.ai?.personaName ??
                      s.t('chat.ai.assistant')
                : null);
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
                  typingName != null
                      ? s.t('chat.typing', {'name': typingName})
                      : s.t('chat.typingTeam'),
                  key: const ValueKey('feeddesk.chat.typing'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            if (thread.canHandoff) _talkToHuman(context, s),
            _composer(context, s),
          ],
        );
      },
    );
  }

  Widget _talkToHuman(BuildContext context, FeedDeskStrings s) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
    child: Center(
      child: OutlinedButton.icon(
        key: const ValueKey('feeddesk.chat.talkToHuman'),
        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        icon: const Icon(Icons.support_agent, size: 18),
        label: Text(s.t('chat.ai.talkToHuman')),
        onPressed: thread.handingOff ? null : _handoff,
      ),
    ),
  );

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
    final media = sheet.client.mediaPicker;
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
          if (_handoffError)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
              child: Text(
                s.t('error.generic'),
                key: const ValueKey('feeddesk.chat.handoffError'),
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
                      child: _attachments[index].isImage
                          ? Image.memory(
                              _attachments[index].bytes,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            )
                          : _PdfThumbnail(name: _attachments[index].fileName),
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
                  if (!hasShot && picker == null && media == null) {
                    return const SizedBox(width: 8);
                  }
                  return IconButton(
                    key: const ValueKey('feeddesk.chat.attach'),
                    tooltip: s.t('chat.attach'),
                    icon: Icon(Icons.add_circle_outline, color: scheme.primary),
                    onPressed: _remainingSlots > 0
                        ? () => _showAttachmentOptions(context, s, shot)
                        : null,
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
    this.actions = const [],
    this.onAction,
  });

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
      case ChatMessage.aiHandoffEvent:
        final body = message.body;
        return body != null && body.isNotEmpty
            ? body
            : s.t('chat.ai.handedOff');
    }
    final body = message.body;
    return body != null && body.isNotEmpty ? body : null;
  }

  static String senderName(ChatMessage message, FeedDeskStrings s) =>
      message.isAi
      ? message.persona ?? message.senderName ?? s.t('chat.ai.assistant')
      : message.senderName ?? s.t('chat.team');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (message.isSystem) {
      final text = systemText(message, strings);
      if (text == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          ),
        ),
      );
    }
    final mine = message.isMine;
    final shape = FeedDeskShape.of(context);
    final background = mine ? scheme.primary : scheme.surfaceContainerHigh;
    final foreground = mine ? scheme.onPrimary : scheme.onSurface;
    final meta = <String>[
      if (!mine && !message.isAi) senderName(message, strings),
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
                        if (attachment.isImage)
                          _image(
                            context,
                            Image.memory(attachment.bytes, fit: BoxFit.cover),
                          )
                        else
                          _fileRow(attachment.fileName, foreground),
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
                          _fileRow(
                            attachment.fileName ?? attachment.id,
                            foreground,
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
            _meta(context, meta),
        ],
      ),
    );
  }

  Widget _meta(BuildContext context, String meta) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final text = Text(
      [
        if (meta.isNotEmpty) meta,
        if (showRead) strings.t('chat.read'),
      ].join(' · '),
      style: style,
    );
    if (!message.isAi) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: Text(senderName(message, strings), style: style)),
        const SizedBox(width: 4),
        AiBadge(label: strings.t('chat.ai.badge')),
        Text(' · ', style: style),
        Flexible(child: text),
      ],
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

  Widget _fileRow(String name, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.insert_drive_file_outlined, color: color, size: 18),
        const SizedBox(width: 6),
        Flexible(
          child: Text(name, style: TextStyle(color: color)),
        ),
      ],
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

class AiBadge extends StatelessWidget {
  const AiBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      key: const ValueKey('feeddesk.chat.aiBadge'),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

enum _AttachmentChoice { screenshot, photo, pdf, custom, cancel }

class _PdfThumbnail extends StatelessWidget {
  const _PdfThumbnail({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 64,
      height: 64,
      color: scheme.surfaceContainerHigh,
      padding: const EdgeInsets.all(4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.picture_as_pdf_outlined, color: scheme.primary),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}
