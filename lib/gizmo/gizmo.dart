import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter_scene/scene.dart' show Camera, Size2D;
import 'package:vector_math/vector_math.dart' as vm;

/// The transform tool the gizmo currently edits.
enum GizmoMode { move, rotate, scale }

/// A grabbable gizmo handle.
enum GizmoHandle { axisX, axisY, axisZ, uniform }

/// On-screen length of the gizmo axis handles, in logical pixels.
const double kGizmoHandlePx = 90.0;

/// Axes whose projected screen length is below this are collapsed and not
/// hit-testable (they point nearly straight at the camera).
const double kGizmoMinProjectedPx = 4.0;

/// Hit-test radii, in logical pixels.
const double kGizmoAxisHitThresholdPx = 10.0;
const double kGizmoRingHitThresholdPx = 8.0;

/// Number of segments in a rotation ring polyline (49 points, first == last).
const int kGizmoRingSegments = 48;

const double _kUniformProjectionScale = 0.7071067811865476; // 1 / sqrt(2)

/// Screen-space geometry for one gizmo handle.
class GizmoHandleGeometry {
  GizmoHandleGeometry({
    required this.handle,
    required this.axisIndex,
    required this.collapsed,
    required this.start,
    required this.end,
    required this.ring,
    required this.axisWorld,
    required this.projectedPxPerWorldUnit,
    required this.handleLengthPx,
  });

  /// Which handle this geometry describes.
  final GizmoHandle handle;

  /// 0 = X, 1 = Y, 2 = Z, or null for the uniform center cube.
  final int? axisIndex;

  /// True when the handle projects too small to draw or hit-test.
  final bool collapsed;

  /// Screen pivot for move/scale lines and rotate rings (the rig origin).
  final Offset start;

  /// Screen tip for move/scale lines; same as [start] for rotate/uniform.
  final Offset end;

  /// Closed ring polyline (first point repeated at the end) for rotate mode.
  /// Empty for move/scale.
  final List<Offset> ring;

  /// World-space unit direction of this handle's local axis.
  final vm.Vector3 axisWorld;

  /// Projected pixels per world unit along this axis at the pivot.
  final double projectedPxPerWorldUnit;

  /// On-screen handle length in pixels used as the reference for scaling.
  final double handleLengthPx;

  bool get isRing => ring.isNotEmpty;
}

/// Complete screen-space gizmo geometry for the current frame.
class GizmoGeometry {
  GizmoGeometry({
    required this.mode,
    required this.viewportSize,
    required this.pivot,
    required this.handles,
    required this.handleLengthPx,
  });

  final GizmoMode mode;
  final Size viewportSize;

  /// Screen position of the rig origin, or null if behind the camera.
  final Offset? pivot;

  final List<GizmoHandleGeometry> handles;
  final double handleLengthPx;

  GizmoHandleGeometry? handleFor(GizmoHandle handle) {
    for (final h in handles) {
      if (h.handle == handle) return h;
    }
    return null;
  }
}

/// The screen-space gizmo geometry for the rig pivot and basis axes.
///
/// Axis handles keep a constant [handlePx] screen length regardless of camera
/// distance by scaling their projected unit direction. An axis whose projected
/// unit length is below [kGizmoMinProjectedPx] is marked collapsed.
GizmoGeometry computeGizmoGeometry({
  required Camera camera,
  required Size viewportSize,
  required vm.Vector3 pivotWorld,
  required vm.Vector3 axisX,
  required vm.Vector3 axisY,
  required vm.Vector3 axisZ,
  required GizmoMode mode,
  double handlePx = kGizmoHandlePx,
}) {
  final axes = <vm.Vector3>[
    _safeNormalized(axisX),
    _safeNormalized(axisY),
    _safeNormalized(axisZ),
  ];
  const ids = [GizmoHandle.axisX, GizmoHandle.axisY, GizmoHandle.axisZ];
  final pivotProjection = camera.worldToScreen(
    pivotWorld,
    Size2D(viewportSize.width, viewportSize.height),
  );
  if (pivotProjection == null) {
    return GizmoGeometry(
      mode: mode,
      viewportSize: viewportSize,
      pivot: null,
      handles: const [],
      handleLengthPx: handlePx,
    );
  }
  final pivotScreen = Offset(pivotProjection.x, pivotProjection.y);

  // Projected pixels per world unit and screen direction of each axis.
  final pxPerUnit = List<double>.filled(3, 0.0);
  final dirs = List<Offset?>.filled(3, null);
  for (var i = 0; i < 3; i++) {
    final tipProjection = camera.worldToScreen(
      pivotWorld + axes[i],
      Size2D(viewportSize.width, viewportSize.height),
    );
    if (tipProjection == null) continue;
    final tipScreen = Offset(tipProjection.x, tipProjection.y);
    final delta = tipScreen - pivotScreen;
    final len = delta.distance;
    pxPerUnit[i] = len;
    if (len > 1e-6) dirs[i] = delta / math.max(len, 1e-3);
  }

  final handles = <GizmoHandleGeometry>[];
  if (mode == GizmoMode.move || mode == GizmoMode.scale) {
    for (var i = 0; i < 3; i++) {
      final len = pxPerUnit[i];
      final dir = dirs[i];
      final collapsed = dir == null || len < kGizmoMinProjectedPx;
      handles.add(
        GizmoHandleGeometry(
          handle: ids[i],
          axisIndex: i,
          collapsed: collapsed,
          start: pivotScreen,
          end: collapsed ? pivotScreen : pivotScreen + dir * handlePx,
          ring: const [],
          axisWorld: axes[i].clone(),
          projectedPxPerWorldUnit: len,
          handleLengthPx: handlePx,
        ),
      );
    }
  } else {
    // Rotate: each axis gets a ring in the world plane perpendicular to it,
    // projected through the camera. The ring's world radius is chosen so the
    // projected ring is roughly handlePx across.
    for (var i = 0; i < 3; i++) {
      final j = (i + 1) % 3;
      final k = (i + 2) % 3;
      final perpPx = math.max(math.max(pxPerUnit[j], pxPerUnit[k]), 1e-3);
      final radiusWorld = handlePx / perpPx;
      final u = axes[j];
      final v = axes[k];
      final ring = <Offset>[];
      var minX = double.infinity;
      var maxX = -double.infinity;
      var minY = double.infinity;
      var maxY = -double.infinity;
      var behindCamera = false;
      for (var s = 0; s <= kGizmoRingSegments; s++) {
        final theta = 2 * math.pi * s / kGizmoRingSegments;
        final world =
            pivotWorld +
            u * (math.cos(theta) * radiusWorld) +
            v * (math.sin(theta) * radiusWorld);
        final screenProjection = camera.worldToScreen(
          world,
          Size2D(viewportSize.width, viewportSize.height),
        );
        if (screenProjection == null) {
          behindCamera = true;
          break;
        }
        final screen = Offset(screenProjection.x, screenProjection.y);
        ring.add(screen);
        minX = math.min(minX, screen.dx);
        maxX = math.max(maxX, screen.dx);
        minY = math.min(minY, screen.dy);
        maxY = math.max(maxY, screen.dy);
      }
      var collapsed = behindCamera || ring.length < 2;
      if (!collapsed) {
        if (maxX - minX < kGizmoMinProjectedPx &&
            maxY - minY < kGizmoMinProjectedPx) {
          collapsed = true;
        }
      }
      handles.add(
        GizmoHandleGeometry(
          handle: ids[i],
          axisIndex: i,
          collapsed: collapsed,
          start: pivotScreen,
          end: pivotScreen,
          ring: collapsed ? const [] : ring,
          axisWorld: axes[i].clone(),
          projectedPxPerWorldUnit: pxPerUnit[i],
          handleLengthPx: handlePx,
        ),
      );
    }
  }

  if (mode == GizmoMode.scale) {
    handles.add(
      GizmoHandleGeometry(
        handle: GizmoHandle.uniform,
        axisIndex: null,
        collapsed: false,
        start: pivotScreen,
        end: pivotScreen,
        ring: const [],
        axisWorld: vm.Vector3.zero(),
        projectedPxPerWorldUnit: 0,
        handleLengthPx: handlePx,
      ),
    );
  }

  return GizmoGeometry(
    mode: mode,
    viewportSize: viewportSize,
    pivot: pivotScreen,
    handles: handles,
    handleLengthPx: handlePx,
  );
}

vm.Vector3 _safeNormalized(vm.Vector3 v) {
  final len = v.length;
  if (len < 1e-9) return vm.Vector3(0, 0, 1);
  return v / len;
}

/// Returns the handle under [pointer], or null if none is within its hit
/// threshold. Picks the nearest handle; near-ties prefer the handle whose tip
/// (or uniform cube) is closer to the pointer.
GizmoHandle? hitTestGizmo(Offset pointer, GizmoGeometry geometry) {
  if (geometry.pivot == null) return null;
  // The uniform center cube is drawn on top of the axis lines; when the
  // pointer is on the cube it wins over the axes that start at the pivot.
  for (final h in geometry.handles) {
    if (h.handle == GizmoHandle.uniform &&
        !h.collapsed &&
        (pointer - h.start).distance <= kGizmoAxisHitThresholdPx) {
      return GizmoHandle.uniform;
    }
  }
  GizmoHandle? best;
  var bestDistance = double.infinity;
  var bestTipDistance = double.infinity;
  var bestPriority = -1;
  const eps = 1e-6;

  for (final h in geometry.handles) {
    if (h.collapsed || h.handle == GizmoHandle.uniform) continue;
    double distance;
    double tipDistance;
    int priority;
    if (geometry.mode == GizmoMode.rotate) {
      distance = _distanceToPolyline(pointer, h.ring);
      if (distance > kGizmoRingHitThresholdPx) continue;
      tipDistance = distance;
      priority = 1;
    } else {
      distance = _distanceToSegment(pointer, h.start, h.end);
      if (distance > kGizmoAxisHitThresholdPx) continue;
      tipDistance = (pointer - h.end).distance;
      priority = 2;
    }

    var better = distance < bestDistance - eps;
    if (!better && (distance - bestDistance).abs() <= eps) {
      if (tipDistance < bestTipDistance - eps) {
        better = true;
      } else if ((tipDistance - bestTipDistance).abs() <= eps &&
          priority > bestPriority) {
        better = true;
      }
    }
    if (better) {
      best = h.handle;
      bestDistance = distance;
      bestTipDistance = tipDistance;
      bestPriority = priority;
    }
  }
  return best;
}

double _distanceToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 < 1e-9) return (p - a).distance;
  final t = (((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2)
      .clamp(0.0, 1.0)
      .toDouble();
  final closest = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
  return (p - closest).distance;
}

double _distanceToPolyline(Offset p, List<Offset> points) {
  if (points.isEmpty) return double.infinity;
  if (points.length == 1) return (p - points.first).distance;
  var best = double.infinity;
  for (var i = 0; i < points.length - 1; i++) {
    best = math.min(best, _distanceToSegment(p, points[i], points[i + 1]));
  }
  // Close the ring if the caller supplied an unclosed polyline.
  if ((points.first - points.last).distance > 1e-6) {
    best = math.min(best, _distanceToSegment(p, points.last, points.first));
  }
  return best;
}

/// Projects a pointer drag delta onto the handle's screen direction.
///
/// Axis handles use the unit vector from pivot to tip. The uniform center cube
/// uses a horizontal+vertical diagonal projection so dragging right or up
/// grows and dragging left or down shrinks.
double projectPointerDeltaOnHandle(
  GizmoHandleGeometry handle,
  Offset pointerDelta,
) {
  if (handle.handle == GizmoHandle.uniform) {
    return (pointerDelta.dx - pointerDelta.dy) * _kUniformProjectionScale;
  }
  final d = handle.end - handle.start;
  final len = math.max(d.distance, 1e-3);
  final unit = d / len;
  return pointerDelta.dx * unit.dx + pointerDelta.dy * unit.dy;
}

/// Converts a move-handle pointer delta into a world-space translation along
/// the handle's axis: `axisWorld * (pixelDelta / projectedPxPerWorldUnit)`.
vm.Vector3 moveDeltaForDrag(GizmoHandleGeometry handle, Offset pointerDelta) {
  final pixelDelta = projectPointerDeltaOnHandle(handle, pointerDelta);
  final pxPerUnit = math.max(handle.projectedPxPerWorldUnit, 1e-3);
  return handle.axisWorld * (pixelDelta / pxPerUnit);
}

/// Scale factor for a drag event: `1 + pixelDelta / projectedAxisLengthPx`,
/// clamped to `[0.2, 5]` per event.
double scaleFactorForDrag(GizmoHandleGeometry handle, Offset pointerDelta) {
  final pixelDelta = projectPointerDeltaOnHandle(handle, pointerDelta);
  final referencePx = math.max(handle.handleLengthPx, 1e-3);
  final factor = 1 + pixelDelta / referencePx;
  return factor.clamp(0.2, 5.0).toDouble();
}

/// Angle of [pointer] around the screen [pivot], in radians.
double rotationAngleAt(Offset pointer, Offset pivot) =>
    math.atan2(pointer.dy - pivot.dy, pointer.dx - pivot.dx);

/// Wraps an angle delta into `(-pi, pi]`.
double wrappedAngleDelta(double delta) =>
    math.atan2(math.sin(delta), math.cos(delta));

/// Incremental rotation angle for a drag event around [handle]'s axis.
///
/// The screen angle delta is wrapped and its sign is flipped when the axis
/// points away from the camera (`dot(axisWorld, camera.forward) > 0`), so the
/// model follows the pointer from either side.
double rotationDeltaForDrag({
  required GizmoHandleGeometry handle,
  required Offset pivotScreen,
  required Offset lastPointer,
  required Offset pointer,
  required vm.Vector3 cameraForward,
}) {
  final from = rotationAngleAt(lastPointer, pivotScreen);
  final to = rotationAngleAt(pointer, pivotScreen);
  var delta = wrappedAngleDelta(to - from);
  if (handle.axisWorld.dot(cameraForward) > 0) delta = -delta;
  return delta;
}
