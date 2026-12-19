import 'package:flutter_scene/scene.dart' show Camera;
import 'package:material_ui/material_ui.dart';

import '../controllers/transform_editor_controller.dart';
import '../gizmo/gizmo.dart';

const Color kGizmoColorX = Color(0xFFE53935);
const Color kGizmoColorY = Color(0xFF43A047);
const Color kGizmoColorZ = Color(0xFF1E88E5);
const Color kGizmoColorUniform = Color(0xFFE0E0E0);

/// Paints the Unity-style transform gizmo above the rendered scene.
///
/// The overlay only paints: hover/active handles and drag sessions are owned by
/// the viewport input router. It repaints whenever [repaint] ticks (camera /
/// animation frame) or the [editor] controller changes.
class GizmoOverlay extends StatelessWidget {
  const GizmoOverlay({
    super.key,
    required this.editor,
    required this.camera,
    required this.viewportSize,
    required this.repaint,
    this.hoverHandle,
    this.activeHandle,
    this.handleLengthPx = kGizmoHandlePx,
  });

  final TransformEditorController editor;
  final Camera camera;
  final Size viewportSize;
  final Listenable repaint;
  final GizmoHandle? hoverHandle;
  final GizmoHandle? activeHandle;
  final double handleLengthPx;

  @override
  Widget build(BuildContext context) {
    final signal = Listenable.merge([repaint, editor]);
    return IgnorePointer(
      child: CustomPaint(
        size: viewportSize,
        painter: GizmoPainter(
          editor: editor,
          camera: camera,
          viewportSize: viewportSize,
          hoverHandle: hoverHandle,
          activeHandle: activeHandle,
          handleLengthPx: handleLengthPx,
          repaint: signal,
        ),
      ),
    );
  }
}

class GizmoPainter extends CustomPainter {
  GizmoPainter({
    required this.editor,
    required this.camera,
    required this.viewportSize,
    required this.repaint,
    required this.hoverHandle,
    required this.activeHandle,
    required this.handleLengthPx,
  }) : super(repaint: repaint);

  final TransformEditorController editor;
  final Camera camera;
  final Size viewportSize;
  final Listenable repaint;
  final GizmoHandle? hoverHandle;
  final GizmoHandle? activeHandle;
  final double handleLengthPx;

  Color _colorFor(GizmoHandle handle, bool highlighted) {
    final base = switch (handle) {
      GizmoHandle.axisX => kGizmoColorX,
      GizmoHandle.axisY => kGizmoColorY,
      GizmoHandle.axisZ => kGizmoColorZ,
      GizmoHandle.uniform => kGizmoColorUniform,
    };
    return highlighted ? Color.lerp(base, Colors.white, 0.45)! : base;
  }

  bool _isHighlighted(GizmoHandle handle) =>
      handle == activeHandle || handle == hoverHandle;

  @override
  void paint(Canvas canvas, Size size) {
    final viewport = viewportSize.isEmpty ? size : viewportSize;
    final geometry = computeGizmoGeometry(
      camera: camera,
      viewportSize: viewport,
      pivotWorld: editor.worldPosition,
      axisX: editor.axisX,
      axisY: editor.axisY,
      axisZ: editor.axisZ,
      mode: editor.mode,
      handlePx: handleLengthPx,
    );
    final pivot = geometry.pivot;
    if (pivot == null) return;

    GizmoHandleGeometry? uniform;
    for (final handle in geometry.handles) {
      if (handle.handle == GizmoHandle.uniform) {
        uniform = handle;
        continue;
      }
      if (handle.collapsed) continue;
      final highlighted = _isHighlighted(handle.handle);
      final color = _colorFor(handle.handle, highlighted);
      final strokeWidth = highlighted ? 4.0 : 2.5;

      if (geometry.mode == GizmoMode.rotate) {
        if (handle.ring.isEmpty) continue;
        final path = Path()..moveTo(handle.ring.first.dx, handle.ring.first.dy);
        for (var i = 1; i < handle.ring.length; i++) {
          path.lineTo(handle.ring[i].dx, handle.ring[i].dy);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
        continue;
      }

      final linePaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(handle.start, handle.end, linePaint);

      final delta = handle.end - handle.start;
      final length = delta.distance;
      if (length < 1e-3) continue;
      final dir = delta / length;
      final perp = Offset(-dir.dy, dir.dx);

      if (geometry.mode == GizmoMode.move) {
        // Arrowhead cone.
        final tip = handle.end + dir * 4.0;
        final baseCenter = handle.end - dir * 8.0;
        final path = Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(baseCenter.dx + perp.dx * 6.0, baseCenter.dy + perp.dy * 6.0)
          ..lineTo(baseCenter.dx - perp.dx * 6.0, baseCenter.dy - perp.dy * 6.0)
          ..close();
        canvas.drawPath(path, Paint()..color = color);
      } else {
        // Scale cube at the tip.
        final half = highlighted ? 6.5 : 5.5;
        final rect = Rect.fromCircle(center: handle.end, radius: half);
        canvas.drawRect(rect, Paint()..color = color);
        canvas.drawRect(
          rect,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0,
        );
      }
    }

    if (uniform != null && !uniform.collapsed) {
      final highlighted = _isHighlighted(GizmoHandle.uniform);
      final color = _colorFor(GizmoHandle.uniform, highlighted);
      final half = highlighted ? 7.5 : 6.0;
      final rect = Rect.fromCircle(center: uniform.start, radius: half);
      canvas.drawRect(rect, Paint()..color = color);
      canvas.drawRect(
        rect,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );
    }

    // Small pivot dot.
    canvas.drawCircle(
      pivot,
      2.5,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(covariant GizmoPainter oldDelegate) =>
      oldDelegate.editor != editor ||
      oldDelegate.camera != camera ||
      oldDelegate.viewportSize != viewportSize ||
      oldDelegate.hoverHandle != hoverHandle ||
      oldDelegate.activeHandle != activeHandle ||
      oldDelegate.handleLengthPx != handleLengthPx ||
      oldDelegate.repaint != repaint;
}
