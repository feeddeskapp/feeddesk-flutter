import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

enum AnnotationTool { draw, arrow, text, blur }

sealed class Annotation {
  const Annotation();
}

class StrokeAnnotation extends Annotation {
  StrokeAnnotation(this.points);

  final List<Offset> points;
}

class ArrowAnnotation extends Annotation {
  ArrowAnnotation(this.start, this.end);

  final Offset start;
  Offset end;
}

class TextAnnotation extends Annotation {
  const TextAnnotation(this.position, this.text);

  final Offset position;
  final String text;
}

class BlurAnnotation extends Annotation {
  BlurAnnotation(this.start, this.end);

  final Offset start;
  Offset end;

  Rect get rect => Rect.fromPoints(start, end);
}

class AnnotationPainter extends CustomPainter {
  AnnotationPainter({
    required this.image,
    required this.annotations,
    required this.color,
    required this.textDirection,
    this.pixelated,
    this.revision = 0,
  });

  final ui.Image image;
  final ui.Image? pixelated;
  final List<Annotation> annotations;
  final Color color;
  final TextDirection textDirection;
  final int revision;

  Size get imageSize => Size(image.width.toDouble(), image.height.toDouble());

  double get strokeWidth => math.max(3, image.width * 0.008);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / image.width, size.height / image.height);
    paintImageSpace(canvas);
    canvas.restore();
  }

  void paintImageSpace(Canvas canvas) {
    final full = Offset.zero & imageSize;
    canvas.drawImageRect(image, full, full, Paint());
    final stroke = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final annotation in annotations) {
      switch (annotation) {
        case StrokeAnnotation(:final points):
          _paintStroke(canvas, points, stroke);
        case ArrowAnnotation(:final start, :final end):
          _paintArrow(canvas, start, end, stroke);
        case TextAnnotation(:final position, :final text):
          _paintText(canvas, position, text);
        case BlurAnnotation():
          _paintBlur(canvas, annotation.rect);
      }
    }
  }

  void _paintStroke(Canvas canvas, List<Offset> points, Paint paint) {
    if (points.isEmpty) return;
    if (points.length == 1) {
      canvas.drawCircle(
        points.first,
        strokeWidth / 2,
        Paint()..color = paint.color,
      );
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, paint);
  }

  void _paintArrow(Canvas canvas, Offset start, Offset end, Paint paint) {
    canvas.drawLine(start, end, paint);
    final delta = end - start;
    if (delta.distance < 1) return;
    final angle = math.atan2(delta.dy, delta.dx);
    final head = math.max(strokeWidth * 4, 18.0);
    const spread = math.pi / 7;
    final path = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - head * math.cos(angle - spread),
        end.dy - head * math.sin(angle - spread),
      )
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - head * math.cos(angle + spread),
        end.dy - head * math.sin(angle + spread),
      );
    canvas.drawPath(path, paint);
  }

  void _paintText(Canvas canvas, Offset position, String text) {
    final fontSize = math.max(14.0, image.width * 0.045);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: textDirection,
      maxLines: 4,
    )..layout(maxWidth: image.width * 0.8);
    final padding = fontSize * 0.3;
    final box = Rect.fromLTWH(
      position.dx - padding,
      position.dy - padding,
      painter.width + padding * 2,
      painter.height + padding * 2,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(padding)),
      Paint()..color = const Color(0xE6FFFFFF),
    );
    painter.paint(canvas, position);
    painter.dispose();
  }

  void _paintBlur(Canvas canvas, Rect rect) {
    final source = pixelated;
    canvas.save();
    canvas.clipRect(rect);
    if (source != null) {
      canvas.drawImageRect(
        source,
        Offset.zero & Size(source.width.toDouble(), source.height.toDouble()),
        Offset.zero & imageSize,
        Paint()..filterQuality = FilterQuality.none,
      );
    } else {
      canvas.drawRect(rect, Paint()..color = const Color(0xFF808080));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(AnnotationPainter oldDelegate) =>
      oldDelegate.revision != revision ||
      oldDelegate.image != image ||
      oldDelegate.pixelated != pixelated ||
      oldDelegate.color != color;
}

class AnnotationRenderer {
  const AnnotationRenderer._();

  static Future<ui.Image> pixelate(ui.Image image, {int block = 24}) async {
    final width = math.max(1, image.width ~/ block);
    final height = math.max(1, image.height ~/ block);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & Size(width.toDouble(), height.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final small = await picture.toImage(width, height);
    picture.dispose();
    return small;
  }

  static Future<(ui.Image, Uint8List)> render(AnnotationPainter painter) async {
    final recorder = ui.PictureRecorder();
    painter.paintImageSpace(Canvas(recorder));
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      painter.image.width,
      painter.image.height,
    );
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return (image, data!.buffer.asUint8List());
  }
}
