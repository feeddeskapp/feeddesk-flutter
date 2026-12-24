import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../core/api_client.dart';
import '../core/chat/chat_models.dart';
import '../core/feedback_service.dart';
import '../core/models.dart';
import '../feeddesk_client.dart';
import '../i18n/feeddesk_strings.dart';
import 'annotation/annotation_editor.dart';
import 'feeddesk_theme.dart';
import 'screenshot.dart';

class FeedDeskHomeEntry {
  const FeedDeskHomeEntry({
    required this.id,
    required this.icon,
    required this.titleKey,
    required this.descriptionKey,
    this.type,
  });

  final String id;
  final IconData icon;
  final String titleKey;
  final String descriptionKey;
  final FeedbackType? type;

  static const feedbackEntries = <FeedDeskHomeEntry>[
    FeedDeskHomeEntry(
      id: 'bug',
      icon: Icons.bug_report_outlined,
      titleKey: 'type.bug.title',
      descriptionKey: 'type.bug.description',
      type: FeedbackType.bug,
    ),
    FeedDeskHomeEntry(
      id: 'feature',
      icon: Icons.lightbulb_outline,
      titleKey: 'type.feature.title',
      descriptionKey: 'type.feature.description',
      type: FeedbackType.feature,
    ),
    FeedDeskHomeEntry(
      id: 'general',
      icon: Icons.chat_bubble_outline,
      titleKey: 'type.general.title',
      descriptionKey: 'type.general.description',
      type: FeedbackType.general,
    ),
  ];
}

enum _Step { home, form, success, error }

enum FeedDeskErrorKind { generic, offline, unavailable }

class FeedbackFlow extends StatefulWidget {
  const FeedbackFlow({
    super.key,
    required this.client,
    required this.strings,
    required this.captureScreenshot,
    required this.onClose,
    this.initialType,
    this.onOpenMyFeedback,
  });

  final FeedDeskClient client;
  final FeedDeskStrings strings;
  final Future<ScreenshotState> Function() captureScreenshot;
  final VoidCallback onClose;
  final FeedbackType? initialType;
  final VoidCallback? onOpenMyFeedback;

  @override
  State<FeedbackFlow> createState() => _FeedbackFlowState();
}

class _FeedbackFlowState extends State<FeedbackFlow> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  final _email = TextEditingController();
  _Step _step = _Step.home;
  FeedbackType _type = FeedbackType.bug;
  int? _rating;
  bool _sending = false;
  bool _showValidation = false;
  FeedDeskErrorKind _error = FeedDeskErrorKind.generic;
  ScreenshotState _shot = const ScreenshotState.idle();
  FeedDeskAttachment? _photo;
  bool _photoError = false;

  FeedDeskStrings get s => widget.strings;

  FeedDeskAttachment? get _attachment {
    final png = _shot.png;
    return _photo ?? (png == null ? null : FeedDeskAttachment.screenshot(png));
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialType;
    if (initial != null) _openForm(initial, notify: false);
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    _email.dispose();
    super.dispose();
  }

  void _openForm(FeedbackType type, {bool notify = true}) {
    void apply() {
      _type = type;
      _step = _Step.form;
    }

    notify ? setState(apply) : apply();
  }

  Future<void> _submit() async {
    if (_sending) return;
    if (_message.text.trim().isEmpty) {
      setState(() => _showValidation = true);
      SemanticsService.sendAnnouncement(
        View.of(context),
        s.t('form.message.required'),
        Directionality.of(context),
      );
      return;
    }
    setState(() {
      _sending = true;
      _showValidation = false;
    });
    final draft = FeedbackDraft(
      type: _type,
      message: _message.text,
      title: _title.text,
      rating: _rating,
      email: _email.text,
      attachment: _attachment,
    );
    try {
      await widget.client.feedback.submit(draft);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _step = _Step.success;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = switch (error) {
          FeedDeskNetworkException() => FeedDeskErrorKind.offline,
          FeedDeskApiException(isUnavailable: true) =>
            FeedDeskErrorKind.unavailable,
          _ => FeedDeskErrorKind.generic,
        };
        _step = _Step.error;
      });
    }
  }

  Future<void> _addScreenshot() async {
    setState(() {
      _photoError = false;
      _shot = const ScreenshotState.capturing();
    });
    final shot = await widget.captureScreenshot();
    if (mounted) setState(() => _shot = shot);
  }

  Future<void> _addPhoto(FeedDeskMediaPicker picker) async {
    FeedDeskAttachment? photo;
    var failed = false;
    try {
      final picked = await picker.pickImages(context, limit: 1);
      if (picked.isEmpty) return;
      photo = picked.first;
      failed = !photo.isImage || !photo.isAccepted;
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _photoError = failed;
      _photo = failed ? null : photo;
      _shot = const ScreenshotState.idle();
    });
  }

  void _removeAttachment() => setState(() {
    _photo = null;
    _shot = const ScreenshotState.idle();
  });

  Future<void> _editScreenshot() async {
    final image = _shot.image;
    if (image == null) return;
    final result = await Navigator.of(context).push<AnnotatedScreenshot>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AnnotationEditor(image: image, strings: s),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _shot = ScreenshotState.ready(result.image, result.png);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_step) {
      _Step.home => _home(context),
      _Step.form => _form(context),
      _Step.success => _status(
        context,
        icon: Icons.check_circle_outline,
        title: s.t('success.title'),
        message: s.t('success.message'),
        primaryLabel: s.t('action.close'),
        onPrimary: widget.onClose,
      ),
      _Step.error => _status(
        context,
        icon: _error == FeedDeskErrorKind.offline
            ? Icons.wifi_off_rounded
            : Icons.error_outline,
        message: s.t(switch (_error) {
          FeedDeskErrorKind.offline => 'error.offline',
          FeedDeskErrorKind.unavailable => 'error.unavailable',
          FeedDeskErrorKind.generic => 'error.generic',
        }),
        primaryLabel: s.t('action.retry'),
        onPrimary: () {
          setState(() => _step = _Step.form);
          _submit();
        },
        secondaryLabel: s.t('action.back'),
        onSecondary: () => setState(() => _step = _Step.form),
      ),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context),
        Flexible(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: KeyedSubtree(key: ValueKey(_step), child: body),
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final showBack = _step == _Step.form && widget.initialType == null;
    final title = switch (_step) {
      _Step.form => s.t('type.${_type.wireName}.title'),
      _ => s.t('home.title'),
    };
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 0),
      child: Row(
        children: [
          if (showBack)
            IconButton(
              tooltip: s.t('action.back'),
              icon: const BackButtonIcon(),
              onPressed: () => setState(() => _step = _Step.home),
            )
          else
            const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                _step == _Step.success || _step == _Step.error ? '' : title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
          IconButton(
            tooltip: s.t('action.close'),
            icon: const Icon(Icons.close),
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _home(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final entries = widget.client.remoteConfig?.feedbackEnabled == false
        ? const <FeedDeskHomeEntry>[]
        : FeedDeskHomeEntry.feedbackEntries;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            s.t('home.subtitle'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            Text(s.t('error.unavailable'), style: theme.textTheme.bodyLarge),
          for (final entry in entries) ...[
            _HomeTile(
              icon: entry.icon,
              title: s.t(entry.titleKey),
              description: s.t(entry.descriptionKey),
              onTap: () => _openForm(entry.type!),
            ),
            const SizedBox(height: 10),
          ],
          if (widget.onOpenMyFeedback != null) ...[
            _HomeTile(
              key: const ValueKey('feeddesk.home.myFeedback'),
              icon: Icons.inbox_outlined,
              title: s.t('myFeedback.title'),
              onTap: widget.onOpenMyFeedback!,
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          _PoweredBy(label: s.t('poweredBy')),
        ],
      ),
    );
  }

  Widget _form(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final needsEmail = (widget.client.knownEmail ?? '').isEmpty;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_type == FeedbackType.general) ...[
            _RatingField(
              label: s.t('form.rating.label'),
              valueLabel: (value) =>
                  s.t('form.rating.value', {'rating': value}),
              value: _rating,
              onChanged: (value) => setState(() => _rating = value),
            ),
            const SizedBox(height: 16),
          ],
          if (_type != FeedbackType.general) ...[
            TextField(
              key: const ValueKey('feeddesk.title'),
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
          ],
          TextField(
            key: const ValueKey('feeddesk.message'),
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
              hintText: s.t('form.message.placeholder.${_type.wireName}'),
              alignLabelWithHint: true,
              counterText: '',
              errorText: _showValidation ? s.t('form.message.required') : null,
            ),
          ),
          if (needsEmail) ...[
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('feeddesk.email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: s.t('form.email.label'),
                hintText: s.t('form.email.placeholder'),
              ),
            ),
          ],
          const SizedBox(height: 16),
          _attachmentSection(context),
          const SizedBox(height: 16),
          Text(
            s.t('privacy.note'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const ValueKey('feeddesk.send'),
            onPressed: _sending ? null : _submit,
            child: _sending
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Text(s.t('action.sending')),
                    ],
                  )
                : Text(s.t('action.send')),
          ),
          const SizedBox(height: 12),
          _PoweredBy(label: s.t('poweredBy')),
        ],
      ),
    );
  }

  Widget _attachmentSection(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final attachment = _attachment;
    if (_shot.status == ScreenshotStatus.capturing) {
      return Row(
        children: [
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Text(s.t('screenshot.capturing')),
        ],
      );
    }
    if (attachment != null) return _attachmentPreview(context, attachment);
    final media = widget.client.mediaPicker;
    final error = _photoError
        ? 'chat.attachmentFailed'
        : _shot.status == ScreenshotStatus.failed
        ? 'screenshot.failed'
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('feeddesk.screenshot.add'),
              icon: const Icon(Icons.screenshot_outlined),
              label: Text(s.t('screenshot.add')),
              onPressed: _addScreenshot,
            ),
            if (media != null)
              OutlinedButton.icon(
                key: const ValueKey('feeddesk.photo.add'),
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(s.t('chat.attachPhoto')),
                onPressed: () => _addPhoto(media),
              ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              s.t(error),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
      ],
    );
  }

  Widget _attachmentPreview(
    BuildContext context,
    FeedDeskAttachment attachment,
  ) {
    final radius = FeedDeskShape.of(context).circular(10);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Flexible(
          child: Semantics(
            image: true,
            label: _photo?.fileName ?? s.t('screenshot.add'),
            child: ClipRRect(
              borderRadius: radius,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  borderRadius: radius,
                ),
                child: Image.memory(
                  attachment.bytes,
                  height: 120,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_photo == null)
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(s.t('screenshot.edit')),
                  onPressed: _editScreenshot,
                ),
              TextButton.icon(
                key: const ValueKey('feeddesk.attachment.remove'),
                icon: const Icon(Icons.delete_outline),
                label: Text(s.t('screenshot.remove')),
                onPressed: _removeAttachment,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _status(
    BuildContext context, {
    required IconData icon,
    String? title,
    required String message,
    required String primaryLabel,
    required VoidCallback onPrimary,
    String? secondaryLabel,
    VoidCallback? onSecondary,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(icon, size: 56, color: scheme.primary),
            const SizedBox(height: 16),
            if (title != null) ...[
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            FilledButton(onPressed: onPrimary, child: Text(primaryLabel)),
            if (secondaryLabel != null) ...[
              const SizedBox(height: 8),
              TextButton(onPressed: onSecondary, child: Text(secondaryLabel)),
            ],
          ],
        ),
      ),
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    super.key,
    required this.icon,
    required this.title,
    this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      label: description == null ? title : '$title. $description',
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: FeedDeskShape.of(context).circular(16),
        child: InkWell(
          borderRadius: FeedDeskShape.of(context).circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: FeedDeskShape.of(context).circular(12),
                  ),
                  child: Icon(icon, color: scheme.onPrimaryContainer),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (description != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          description!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RatingField extends StatelessWidget {
  const _RatingField({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String Function(int value) valueLabel;
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              Semantics(
                selected: value == i,
                child: IconButton(
                  key: ValueKey('feeddesk.rating.$i'),
                  tooltip: valueLabel(i),
                  iconSize: 34,
                  color: scheme.tertiary,
                  icon: Icon(
                    (value ?? 0) >= i
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                  ),
                  onPressed: () => onChanged(i),
                ),
              ),
            const SizedBox(width: 8),
            if (value != null)
              Text(valueLabel(value!), style: theme.textTheme.bodyMedium),
          ],
        ),
      ],
    );
  }
}

class _PoweredBy extends StatelessWidget {
  const _PoweredBy({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      textAlign: TextAlign.center,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
