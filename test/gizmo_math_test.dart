import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/gizmo/gizmo.dart';

const Size _viewport = Size(800, 600);

Camera _makeCamera() => PerspectiveCamera(
  position: vm.Vector3(0, 0, 5),
  target: vm.Vector3.zero(),
  up: vm.Vector3(0, 1, 0),
  fovRadiansY: 45 * vm.degrees2Radians,
);

GizmoGeometry _build(
  Camera camera,
  GizmoMode mode, {
  vm.Vector3? pivot,
  vm.Vector3? axisX,
  vm.Vector3? axisY,
  vm.Vector3? axisZ,
}) {
  return computeGizmoGeometry(
    camera: camera,
    viewportSize: _viewport,
    pivotWorld: pivot ?? vm.Vector3.zero(),
    axisX: axisX ?? vm.Vector3(1, 0, 0),
    axisY: axisY ?? vm.Vector3(0, 1, 0),
    axisZ: axisZ ?? vm.Vector3(0, 0, 1),
    mode: mode,
    handlePx: kGizmoHandlePx,
  );
}

void main() {
  group('gizmo projection', () {
    test('move handles project to constant-length screen axes', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.move);
      final pivotProjection = camera.worldToScreen(
        vm.Vector3.zero(),
        Size2D(_viewport.width, _viewport.height),
      )!;
      final pivot = Offset(pivotProjection.x, pivotProjection.y);
      expect(geometry.pivot, pivot);
      expect(pivot.dx, closeTo(400, 1e-6));
      expect(pivot.dy, closeTo(300, 1e-6));

      final x = geometry.handleFor(GizmoHandle.axisX)!;
      expect(x.collapsed, isFalse);
      expect((x.end - x.start).distance, closeTo(kGizmoHandlePx, 1e-6));
      expect(x.end.dx, greaterThan(x.start.dx));
      expect(x.end.dy, closeTo(x.start.dy, 1e-6));

      final y = geometry.handleFor(GizmoHandle.axisY)!;
      expect(y.collapsed, isFalse);
      expect((y.end - y.start).distance, closeTo(kGizmoHandlePx, 1e-6));
      expect(y.end.dy, lessThan(y.start.dy));
      expect(y.end.dx, closeTo(y.start.dx, 1e-6));

      // +Z points toward the camera along the view ray: collapses.
      final z = geometry.handleFor(GizmoHandle.axisZ)!;
      expect(z.collapsed, isTrue);
      expect(z.start, pivot);
      expect(z.end, pivot);

      // Pixels per world unit matches the camera projection.
      final worldTipProjection = camera.worldToScreen(
        vm.Vector3(1, 0, 0),
        Size2D(_viewport.width, _viewport.height),
      )!;
      final worldTip = Offset(worldTipProjection.x, worldTipProjection.y);
      expect(
        x.projectedPxPerWorldUnit,
        closeTo((worldTip - pivot).distance, 1e-6),
      );

      // No uniform cube in move mode.
      expect(geometry.handleFor(GizmoHandle.uniform), isNull);
    });

    test('camera distance does not change the handle screen length', () {
      final near = _build(
        PerspectiveCamera(
          position: vm.Vector3(0, 0, 3),
          target: vm.Vector3.zero(),
        ),
        GizmoMode.move,
      );
      final far = _build(
        PerspectiveCamera(
          position: vm.Vector3(0, 0, 12),
          target: vm.Vector3.zero(),
        ),
        GizmoMode.move,
      );
      final nearX = near.handleFor(GizmoHandle.axisX)!;
      final farX = far.handleFor(GizmoHandle.axisX)!;
      expect((nearX.end - nearX.start).distance, closeTo(kGizmoHandlePx, 1e-6));
      expect((farX.end - farX.start).distance, closeTo(kGizmoHandlePx, 1e-6));
    });

    test('rotate handles are 48-segment ring polylines', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.rotate);
      for (final id in [
        GizmoHandle.axisX,
        GizmoHandle.axisY,
        GizmoHandle.axisZ,
      ]) {
        final h = geometry.handleFor(id)!;
        expect(h.collapsed, isFalse, reason: '$id ring collapsed');
        expect(h.ring.length, kGizmoRingSegments + 1);
        expect((h.ring.first - h.ring.last).distance, closeTo(0, 1e-6));
      }
      // The Z ring (axis along the view ray) is seen face-on and spans ~180px.
      final zRing = geometry.handleFor(GizmoHandle.axisZ)!.ring;
      final xs = zRing.map((p) => p.dx);
      final span = xs.reduce(math.max) - xs.reduce(math.min);
      expect(span, greaterThan(100));
    });

    test(
      'axis parallel to the view ray is collapsed and skipped by hit-test',
      () {
        final camera = PerspectiveCamera(
          position: vm.Vector3(0, 5, 0),
          target: vm.Vector3.zero(),
          up: vm.Vector3(0, 0, 1),
        );
        final geometry = _build(camera, GizmoMode.move);
        final y = geometry.handleFor(GizmoHandle.axisY)!;
        expect(y.collapsed, isTrue);
        expect(geometry.handleFor(GizmoHandle.axisX)!.collapsed, isFalse);

        final pivot = geometry.pivot!;
        expect(hitTestGizmo(pivot, geometry), isNot(GizmoHandle.axisY));
      },
    );

    test('pivot behind the camera yields empty geometry', () {
      final camera = _makeCamera();
      final geometry = computeGizmoGeometry(
        camera: camera,
        viewportSize: _viewport,
        pivotWorld: vm.Vector3(0, 0, 10),
        axisX: vm.Vector3(1, 0, 0),
        axisY: vm.Vector3(0, 1, 0),
        axisZ: vm.Vector3(0, 0, 1),
        mode: GizmoMode.move,
      );
      expect(geometry.pivot, isNull);
      expect(geometry.handles, isEmpty);
      expect(hitTestGizmo(const Offset(400, 300), geometry), isNull);
    });
  });

  group('gizmo hit testing', () {
    test('picks the nearest axis handle and nothing outside the threshold', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.move);
      final x = geometry.handleFor(GizmoHandle.axisX)!;
      final y = geometry.handleFor(GizmoHandle.axisY)!;

      expect(hitTestGizmo(x.end, geometry), GizmoHandle.axisX);
      expect(
        hitTestGizmo(x.end + const Offset(0, 4), geometry),
        GizmoHandle.axisX,
      );
      expect(hitTestGizmo(y.end, geometry), GizmoHandle.axisY);
      expect(
        hitTestGizmo(y.end + const Offset(5, 0), geometry),
        GizmoHandle.axisY,
      );

      final midX = Offset.lerp(x.start, x.end, 0.5)! + const Offset(0, 3);
      expect(hitTestGizmo(midX, geometry), GizmoHandle.axisX);

      expect(hitTestGizmo(const Offset(10, 10), geometry), isNull);
      expect(hitTestGizmo(x.end + const Offset(40, 40), geometry), isNull);
    });

    test('uniform cube is preferred at the pivot in scale mode', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.scale);
      final pivot = geometry.pivot!;
      final x = geometry.handleFor(GizmoHandle.axisX)!;

      expect(hitTestGizmo(pivot, geometry), GizmoHandle.uniform);
      expect(
        hitTestGizmo(pivot + const Offset(3, 2), geometry),
        GizmoHandle.uniform,
      );
      expect(hitTestGizmo(x.end, geometry), GizmoHandle.axisX);
    });

    test('rotate ring hit test uses the 8 px ring threshold', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.rotate);
      final zRing = geometry.handleFor(GizmoHandle.axisZ)!;
      final pivot = geometry.pivot!;
      // Pick a diagonal point on the Z ring, away from the edge-on X/Y rings.
      final onRing = zRing.ring[kGizmoRingSegments ~/ 8];
      // Just outside the ring should still hit within 8px.
      final outward = (onRing - pivot) / (onRing - pivot).distance;
      expect(hitTestGizmo(onRing + outward * 5, geometry), GizmoHandle.axisZ);
      expect(hitTestGizmo(onRing + outward * 30, geometry), isNull);
    });
  });

  group('gizmo drag math', () {
    test('move drag maps pixels to world units along the axis', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.move);
      final x = geometry.handleFor(GizmoHandle.axisX)!;
      final px = x.projectedPxPerWorldUnit;

      final delta = moveDeltaForDrag(x, Offset(px, 0));
      expect(delta.x, closeTo(1, 1e-6));
      expect(delta.y, closeTo(0, 1e-9));
      expect(delta.z, closeTo(0, 1e-9));

      // Off-axis pointer movement is ignored by the projection.
      final delta2 = moveDeltaForDrag(x, Offset(px * 2, 40));
      expect(delta2.x, closeTo(2, 1e-6));
      expect(delta2.y, closeTo(0, 1e-9));

      final y = geometry.handleFor(GizmoHandle.axisY)!;
      final py = y.projectedPxPerWorldUnit;
      // Y points up on screen, so dragging up moves +Y in world.
      final deltaY = moveDeltaForDrag(y, Offset(0, -py));
      expect(deltaY.y, closeTo(1, 1e-6));
      expect(deltaY.x, closeTo(0, 1e-9));
    });

    test('scale drag factor follows pixel delta and clamps to [0.2, 5]', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.scale);
      final x = geometry.handleFor(GizmoHandle.axisX)!;

      expect(
        scaleFactorForDrag(x, const Offset(kGizmoHandlePx, 0)),
        closeTo(2.0, 1e-9),
      );
      expect(scaleFactorForDrag(x, Offset.zero), closeTo(1.0, 1e-9));
      expect(
        scaleFactorForDrag(x, const Offset(kGizmoHandlePx * 10, 0)),
        closeTo(5.0, 1e-9),
      );
      expect(
        scaleFactorForDrag(x, const Offset(-kGizmoHandlePx * 10, 0)),
        closeTo(0.2, 1e-9),
      );

      final uniform = geometry.handleFor(GizmoHandle.uniform)!;
      // Horizontal+vertical projection of a rightward drag is dx / sqrt(2).
      expect(
        scaleFactorForDrag(uniform, Offset(kGizmoHandlePx * math.sqrt2, 0)),
        closeTo(2.0, 1e-9),
      );
      // Dragging up (negative dy) grows too.
      expect(
        scaleFactorForDrag(uniform, Offset(0, -kGizmoHandlePx * math.sqrt2)),
        closeTo(2.0, 1e-9),
      );
      expect(
        scaleFactorForDrag(uniform, const Offset(100000, 0)),
        closeTo(5.0, 1e-9),
      );
      expect(
        scaleFactorForDrag(uniform, const Offset(-100000, 0)),
        closeTo(0.2, 1e-9),
      );
    });

    test('rotation sign flips when the axis points away from the camera', () {
      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.rotate);
      final pivot = geometry.pivot!;
      final last = pivot + const Offset(100, 0);
      final current = pivot + const Offset(0, 100); // +pi/2 screen angle

      final toward = geometry.handleFor(GizmoHandle.axisZ)!;
      expect(toward.axisWorld.dot(camera.forward), lessThan(0));
      final towardDelta = rotationDeltaForDrag(
        handle: toward,
        pivotScreen: pivot,
        lastPointer: last,
        pointer: current,
        cameraForward: camera.forward,
      );
      expect(towardDelta, closeTo(math.pi / 2, 1e-6));

      final away = GizmoHandleGeometry(
        handle: toward.handle,
        axisIndex: toward.axisIndex,
        collapsed: toward.collapsed,
        start: toward.start,
        end: toward.end,
        ring: toward.ring,
        axisWorld: vm.Vector3(0, 0, -1),
        projectedPxPerWorldUnit: toward.projectedPxPerWorldUnit,
        handleLengthPx: toward.handleLengthPx,
      );
      final awayDelta = rotationDeltaForDrag(
        handle: away,
        pivotScreen: pivot,
        lastPointer: last,
        pointer: current,
        cameraForward: camera.forward,
      );
      expect(awayDelta, closeTo(-math.pi / 2, 1e-6));
    });

    test('wrapped angle delta handles the +/-pi seam', () {
      expect(wrappedAngleDelta(math.pi * 0.9), closeTo(math.pi * 0.9, 1e-9));
      expect(wrappedAngleDelta(-math.pi * 1.1), closeTo(math.pi * 0.9, 1e-9));

      final camera = _makeCamera();
      final geometry = _build(camera, GizmoMode.rotate);
      final pivot = geometry.pivot!;
      final x = geometry.handleFor(GizmoHandle.axisX)!;
      // Axis X is perpendicular to the view direction, so no sign flip.
      expect(x.axisWorld.dot(camera.forward), closeTo(0, 1e-9));
      final a = 170 * vm.degrees2Radians;
      final b = -170 * vm.degrees2Radians;
      final last = pivot + Offset(math.cos(a), math.sin(a)) * 100;
      final pointer = pivot + Offset(math.cos(b), math.sin(b)) * 100;
      final delta = rotationDeltaForDrag(
        handle: x,
        pivotScreen: pivot,
        lastPointer: last,
        pointer: pointer,
        cameraForward: camera.forward,
      );
      expect(delta, closeTo(20 * vm.degrees2Radians, 1e-6));
    });
  });
}
