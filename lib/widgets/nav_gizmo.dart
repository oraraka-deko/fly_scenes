import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../controllers/viewport_camera_controller.dart';

/// Screen position of a world axis inside the navigation gizmo, in 0..1
/// offsets from the widget center. +X is right, +Y is up.
Offset navAxisOffset({
  required vm.Vector3 axis,
  required vm.Vector3 cameraRight,
  required vm.Vector3 cameraUp,
}) {
  var x = axis.dot(cameraRight);
  var y = axis.dot(cameraUp);
  final length = math.sqrt(x * x + y * y);
  if (length < 0.2) {
    // The axis points at the camera. Park it on a small ring so both
    // ends stay clickable instead of stacking on the center.
    final angle = math.atan2(axis.y + axis.z * 0.37, axis.x + 0.15);
    return Offset(math.cos(angle) * 0.28, math.sin(angle) * 0.28);
  }
  return Offset(x, y);
}

/// XYZ orientation widget. Clicking an axis looks at the pivot from that side.
class NavGizmo extends StatelessWidget {
  const NavGizmo({super.key, required this.controller, required this.repaint});

  final ViewportCameraController controller;
  final Listenable repaint;

  static const double extent = 112;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repaint,
      builder: (context, _) {
        return SizedBox(
          width: extent,
          height: extent,
          child: _NavGizmoBody(controller: controller),
        );
      },
    );
  }
}

class _NavGizmoBody extends StatelessWidget {
  const _NavGizmoBody({required this.controller});

  final ViewportCameraController controller;

  @override
  Widget build(BuildContext context) {
    final right = controller.right;
    final forward = controller.forward;
    final up = forward.cross(right)..normalize();
    return Tooltip(
      message: 'Click an axis to snap the view',
      child: GestureDetector(
        key: const ValueKey('nav-gizmo'),
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => _snap(details.localPosition, right, up),
        child: CustomPaint(
          painter: _NavGizmoPainter(cameraRight: right, cameraUp: up),
        ),
      ),
    );
  }

  void _snap(Offset local, vm.Vector3 cameraRight, vm.Vector3 cameraUp) {
    final axes = <vm.Vector3>[
      vm.Vector3(1, 0, 0),
      vm.Vector3(-1, 0, 0),
      vm.Vector3(0, 1, 0),
      vm.Vector3(0, -1, 0),
      vm.Vector3(0, 0, 1),
      vm.Vector3(0, 0, -1),
    ];
    final center = const Offset(NavGizmo.extent, NavGizmo.extent) / 2;
    const reach = 38.0;
    vm.Vector3? nearest;
    var best = 16.0;
    for (final axis in axes) {
      final offset = navAxisOffset(
        axis: axis,
        cameraRight: cameraRight,
        cameraUp: cameraUp,
      );
      final tip = center + Offset(offset.dx, -offset.dy) * reach;
      final distance = (tip - local).distance;
      if (distance < best) {
        best = distance;
        nearest = axis;
      }
    }
    if (nearest != null) controller.snapToSide(nearest);
  }
}

class _NavGizmoPainter extends CustomPainter {
  _NavGizmoPainter({required this.cameraRight, required this.cameraUp});

  final vm.Vector3 cameraRight;
  final vm.Vector3 cameraUp;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, 46, Paint()..color = const Color(0xCC1A1C22));
    canvas.drawCircle(
      center,
      46,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x44FFFFFF),
    );
    const reach = 38.0;
    final axes = <(vm.Vector3, Color, String)>[
      (vm.Vector3(-1, 0, 0), Color(0xFF8A4040), ''),
      (vm.Vector3(0, -1, 0), Color(0xFF3E6A40), ''),
      (vm.Vector3(0, 0, -1), Color(0xFF3A4E78), ''),
      (vm.Vector3(1, 0, 0), Color(0xFFE25B5B), 'X'),
      (vm.Vector3(0, 1, 0), Color(0xFF63C56A), 'Y'),
      (vm.Vector3(0, 0, 1), Color(0xFF6AA2F0), 'Z'),
    ];
    for (final (axis, color, label) in axes) {
      final offset = navAxisOffset(
        axis: axis,
        cameraRight: cameraRight,
        cameraUp: cameraUp,
      );
      final tip = center + Offset(offset.dx, -offset.dy) * reach;
      canvas.drawLine(
        center,
        tip,
        Paint()
          ..color = color
          ..strokeWidth = label.isEmpty ? 1.5 : 2.5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(tip, label.isEmpty ? 4 : 7, Paint()..color = color);
      if (label.isNotEmpty) {
        final painter = TextPainter(
          text: TextSpan(
            text: label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        painter.paint(
          canvas,
          tip - Offset(painter.width / 2, painter.height / 2),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NavGizmoPainter oldDelegate) => true;
}
