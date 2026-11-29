import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../feeddesk_client.dart';
import '../../i18n/feeddesk_strings.dart';
import '../feeddesk_theme.dart';
import 'annotation_painter.dart';

class AnnotatedScreenshot {
  const AnnotatedScreenshot(this.image, this.png);

  final ui.Image image;
  final Uint8List png;
}

class AnnotationEditor extends StatefulWidget {
  const AnnotationEditor({
    super.key,
    required this.image,
    required this.strings,
  });

  final ui.Image image;
  final FeedDeskStrings strings;

  @override
  State<AnnotationEditor> createState() => _AnnotationEditorState();
}

class _AnnotationEditorState extends State<AnnotationEditor> {
  final List<Annotation> _annotations = [];
  AnnotationTool _tool = AnnotationTool.draw;
  ui.Image? _pixelated;
  Annotation? _active;
  int _revision = 0;
  bool _saving = false;

  FeedDeskStrings get s => widget.strings;

  @override
  void initState() {
    super.initState();
    AnnotationRenderer.pixelate(widget.image).then((value) {
      if (mounted) setState(() => _pixelated = value);
    });
  }

  @override
  void dispose() {
    _pixelated?.dispose();
    super.dispose();
  }

  AnnotationPainter _painter() => AnnotationPainter(
    image: widget.image,
    pixelated: _pixelated,
    annotations: _annotations,
    color: FeedDeskOptions.coral,
    textDirection: Directionality.of(context),
    revision: _revision,
  );

  void _changed() => setState(() => _revision++);

  void _onPanStart(Offset imagePoint) {
    switch (_tool) {
      case AnnotationTool.draw:
        _active = StrokeAnnotation([imagePoint]);
      case AnnotationTool.arrow:
        _active = ArrowAnnotation(imagePoint, imagePoint);
      case AnnotationTool.blur:
        _active = BlurAnnotation(imagePoint, imagePoint);
      case AnnotationTool.text:
        return;
    }
    _annotations.add(_active!);
    _changed();
  }

  void _onPanUpdate(Offset imagePoint) {
    switch (_active) {
      case StrokeAnnotation(:final points):
        points.add(imagePoint);
      case final ArrowAnnotation arrow:
        arrow.end = imagePoint;
      case final BlurAnnotation blur:
        blur.end = imagePoint;
      default:
        return;
    }
    _changed();
  }

  void _onPanEnd() {
    final active = _active;
    _active = null;
    if (active is BlurAnnotation && active.rect.shortestSide < 4) {
      _annotations.remove(active);
    }
    _changed();
  }

  Future<void> _onTap(Offset imagePoint) async {
    if (_tool != AnnotationTool.text) return;
    final text = await showDialog<String>(
      context: context,
      builder: (context) => _TextInputDialog(strings: s),
    );
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) return;
    _annotations.add(TextAnnotation(imagePoint, text.trim()));
    _changed();
  }

  void _undo() {
    if (_annotations.isEmpty) return;
    _annotations.removeLast();
    _changed();
  }

  Future<void> _done() async {
    if (_annotations.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final (image, png) = await AnnotationRenderer.render(_painter());
    if (!mounted) return;
    Navigator.of(context).pop(AnnotatedScreenshot(image, png));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        leading: IconButton(
          tooltip: s.t('action.cancel'),
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(s.t('annotate.title')),
        actions: [
          IconButton(
            tooltip: s.t('annotate.undo'),
            icon: const Icon(Icons.undo),
            onPressed: _annotations.isEmpty ? null : _undo,
          ),
          TextButton(
            onPressed: _saving ? null : _done,
            child: Text(s.t('annotate.done')),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _canvas()),
            _toolbar(scheme),
          ],
        ),
      ),
    );
  }

  Widget _canvas() {
    final image = widget.image;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = [
            constraints.maxWidth / image.width,
            constraints.maxHeight / image.height,
          ].reduce((a, b) => a < b ? a : b);
          final size = Size(image.width * scale, image.height * scale);
          Offset toImage(Offset local) => Offset(
            (local.dx / scale).clamp(0, image.width.toDouble()),
            (local.dy / scale).clamp(0, image.height.toDouble()),
          );
          return Center(
            child: Semantics(
              image: true,
              label: s.t('annotate.title'),
              child: GestureDetector(
                onPanStart: (d) => _onPanStart(toImage(d.localPosition)),
                onPanUpdate: (d) => _onPanUpdate(toImage(d.localPosition)),
                onPanEnd: (_) => _onPanEnd(),
                onTapUp: (d) => _onTap(toImage(d.localPosition)),
                child: ClipRRect(
                  borderRadius: FeedDeskShape.of(context).circular(8),
                  child: CustomPaint(size: size, painter: _painter()),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _toolbar(ColorScheme scheme) {
    final tools = <(AnnotationTool, IconData, String)>[
      (AnnotationTool.draw, Icons.draw_outlined, s.t('annotate.draw')),
      (AnnotationTool.arrow, Icons.north_east, s.t('annotate.arrow')),
      (AnnotationTool.text, Icons.text_fields, s.t('annotate.text')),
      (AnnotationTool.blur, Icons.blur_on, s.t('annotate.blur')),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (tool, icon, label) in tools)
            ChoiceChip(
              avatar: Icon(icon, size: 18),
              label: Text(label),
              selected: _tool == tool,
              showCheckmark: false,
              onSelected: (_) => setState(() => _tool = tool),
            ),
        ],
      ),
    );
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({required this.strings});

  final FeedDeskStrings strings;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  final _controller = TextEditingController();

  FeedDeskStrings get s => widget.strings;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(s.t('annotate.text')),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(hintText: s.t('annotate.textPlaceholder')),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.t('action.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(s.t('annotate.done')),
        ),
      ],
    );
  }
}
