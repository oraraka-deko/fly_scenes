import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/controllers/viewport_camera_controller.dart';

const Size _viewport = Size(800, 600);

ViewportCameraController _makeController({
  vm.Vector3? pivot,
  double yaw = 0,
  double pitch = 0,
  double distance = 5,
  double minDistance = 0.5,
  double maxDistance = 40,
}) {
  final node = Node(name: 'camera');
  final controller = ViewportCameraController(
    pivot: pivot ?? vm.Vector3.zero(),
    yaw: yaw,
    pitch: pitch,
    distance: distance,
    minDistance: minDistance,
    maxDistance: maxDistance,
    fovYRadians: 50 * vm.degrees2Radians,
  );
  node.addComponent(controller);
  controller.viewportSize = _viewport;
  controller.update(0);
  return controller;
}

void main() {
  group('ViewportCameraController', () {
    test('eye and forward follow the orbit convention', () {
      final c = _makeController(
        pivot: vm.Vector3(0, 1, 0),
        yaw: 0,
        pitch: 0,
        distance: 5,
      );
      expect(c.eye.x, closeTo(0, 1e-9));
      expect(c.eye.y, closeTo(1, 1e-9));
      expect(c.eye.z, closeTo(5, 1e-9));
      expect(c.forward.x, closeTo(0, 1e-9));
      expect(c.forward.y, closeTo(0, 1e-9));
      expect(c.forward.z, closeTo(-1, 1e-9));
      expect(c.right.x, closeTo(1, 1e-9));
    });

    test('orbitBy keeps pivot and distance, clamps pitch', () {
      final c = _makeController(pivot: vm.Vector3(1, 2, 3), distance: 7);
      c.orbitBy(0.5, 0.25);
      expect(c.yaw, closeTo(0.5, 1e-9));
      expect(c.pitch, closeTo(0.25, 1e-9));
      expect(c.pivot, vm.Vector3(1, 2, 3));
      expect(c.distance, closeTo(7, 1e-9));

      c.orbitBy(0, 100);
      expect(c.pitch, closeTo(ViewportCameraController.pitchLimit, 1e-9));
      c.orbitBy(0, -200);
      expect(c.pitch, closeTo(-ViewportCameraController.pitchLimit, 1e-9));
    });

    test(
      'panBy moves pivot and eye in the view plane, scaled by distance/fov',
      () {
        final c = _makeController(distance: 5);
        final eyeBefore = c.eye;
        final wpp =
            2 * 5 * math.tan(25 * vm.degrees2Radians) / _viewport.height;
        c.panBy(100, 0);
        expect(c.pivot.x, closeTo(-100 * wpp, 1e-6));
        expect(c.pivot.y, closeTo(0, 1e-6));
        expect(c.pivot.z, closeTo(0, 1e-6));
        expect(c.eye.x, closeTo(eyeBefore.x - 100 * wpp, 1e-6));
        expect(c.eye.z, closeTo(eyeBefore.z, 1e-6));

        c.panBy(0, 50);
        expect(c.pivot.y, closeTo(50 * wpp, 1e-6));
        expect(c.eye.y, closeTo(eyeBefore.y + 50 * wpp, 1e-6));
      },
    );

    test(
      'zoomBy is exponential, respects limits, and moves eye toward pivot',
      () {
        final c = _makeController(
          distance: 10,
          minDistance: 1,
          maxDistance: 20,
        );
        final eyeBefore = c.eye;
        c.zoomBy(120);
        final expected = 10 * math.exp(-120 / 300);
        expect(c.distance, closeTo(expected, 1e-9));
        final eyeAfter = c.eye;
        expect((eyeAfter - eyeBefore).length, closeTo(10 - expected, 1e-6));
        expect((eyeAfter - c.pivot).length, closeTo(expected, 1e-6));

        c.zoomBy(100000); // clamped per event, repeated below to reach min
        for (var i = 0; i < 50; i++) {
          c.zoomBy(240);
        }
        expect(c.distance, closeTo(1, 1e-9));

        for (var i = 0; i < 50; i++) {
          c.zoomBy(-240);
        }
        expect(c.distance, closeTo(20, 1e-9));
      },
    );

    test('look keeps the eye fixed and re-anchors the pivot along forward', () {
      final c = _makeController(pivot: vm.Vector3(0, 1, 0), distance: 5);
      final eyeBefore = c.eye;
      c.beginLook();
      c.look(100, -50);

      expect(c.isLooking, isTrue);
      expect((c.eye - eyeBefore).length, closeTo(0, 1e-6));
      expect(c.yaw, closeTo(0.5, 1e-9));
      expect(c.pitch, closeTo(-0.25, 1e-9));
      // Pivot lies along the new forward at the same distance from the eye.
      final fromEye = c.pivot - c.eye;
      expect(fromEye.length, closeTo(5, 1e-5));
      expect(fromEye.normalized().dot(c.forward), closeTo(1, 1e-5));

      c.endLook();
      expect(c.isLooking, isFalse);
      final pivotBeforeOrbit = c.pivot;
      final eyeAtEnd = c.eye;
      c.orbitBy(0.3, 0.1);
      expect(c.pivot, pivotBeforeOrbit);
      expect((c.eye - eyeAtEnd).length, greaterThan(0.1));
      expect((c.eye - c.pivot).length, closeTo(5, 1e-6));
    });

    test('look clamps pitch while keeping the eye fixed', () {
      final c = _makeController(distance: 4);
      final eyeBefore = c.eye;
      c.beginLook();
      c.look(0, 100000);
      expect(c.pitch, closeTo(ViewportCameraController.pitchLimit, 1e-9));
      expect((c.eye - eyeBefore).length, closeTo(0, 1e-9));
      c.look(0, -200000);
      expect(c.pitch, closeTo(-ViewportCameraController.pitchLimit, 1e-9));
      expect((c.eye - eyeBefore).length, closeTo(0, 1e-9));
    });

    test('fly keys move eye/pivot in expected directions, Shift boosts', () {
      final c = _makeController(distance: 5);
      c.flySpeed = 3.0;
      c.beginLook();

      void step(LogicalKeyboardKey key, double dt, {bool boost = false}) {
        c.setHeldKey(key, true);
        if (boost) c.setHeldKey(LogicalKeyboardKey.shiftLeft, true);
        c.update(dt);
        c.setHeldKey(key, false);
        if (boost) c.setHeldKey(LogicalKeyboardKey.shiftLeft, false);
      }

      var eyeBefore = c.eye;
      var pivotBefore = c.pivot;
      step(LogicalKeyboardKey.keyW, 0.1);
      expect(c.eye.z - eyeBefore.z, closeTo(-0.3, 1e-6));
      expect(c.pivot.z - pivotBefore.z, closeTo(-0.3, 1e-6));

      eyeBefore = c.eye;
      step(LogicalKeyboardKey.keyW, 0.1, boost: true);
      expect(c.eye.z - eyeBefore.z, closeTo(-1.2, 1e-6));

      eyeBefore = c.eye;
      step(LogicalKeyboardKey.keyS, 0.1);
      expect(c.eye.z - eyeBefore.z, closeTo(0.3, 1e-6));

      eyeBefore = c.eye;
      step(LogicalKeyboardKey.keyD, 0.1);
      expect(c.eye.x - eyeBefore.x, closeTo(0.3, 1e-6));

      eyeBefore = c.eye;
      step(LogicalKeyboardKey.keyA, 0.1);
      expect(c.eye.x - eyeBefore.x, closeTo(-0.3, 1e-6));

      eyeBefore = c.eye;
      step(LogicalKeyboardKey.keyE, 0.1);
      expect(c.eye.y - eyeBefore.y, closeTo(0.3, 1e-6));

      eyeBefore = c.eye;
      step(LogicalKeyboardKey.keyQ, 0.1);
      expect(c.eye.y - eyeBefore.y, closeTo(-0.3, 1e-6));

      eyeBefore = c.eye;
      c.update(0.1);
      expect((c.eye - eyeBefore).length, closeTo(0, 1e-9));
    });

    test('releaseAll clears held keys and ends look', () {
      final c = _makeController();
      c.beginLook();
      c.setHeldKey(LogicalKeyboardKey.keyW, true);
      c.releaseAll();
      expect(c.isLooking, isFalse);
      final eyeBefore = c.eye;
      c.update(0.1);
      expect((c.eye - eyeBefore).length, closeTo(0, 1e-9));
    });

    test('frame centers the pivot, fits bounds, preserves yaw/pitch', () {
      final c = _makeController(yaw: 0.4, pitch: 0.2);
      final bounds = vm.Aabb3.minMax(
        vm.Vector3(-1, 0, -1),
        vm.Vector3(1, 2, 1),
      );
      c.frame(bounds, margin: 1.35);

      expect(c.pivot.x, closeTo(0, 1e-9));
      expect(c.pivot.y, closeTo(1, 1e-9));
      expect(c.pivot.z, closeTo(0, 1e-9));
      expect(c.yaw, closeTo(0.4, 1e-9));
      expect(c.pitch, closeTo(0.2, 1e-9));

      final radius = (bounds.max - bounds.min).length * 0.5;
      final halfFovY = 25 * vm.degrees2Radians;
      final aspect = _viewport.width / _viewport.height;
      final halfFovX = math.atan(math.tan(halfFovY) * aspect);
      final minSin = math.min(math.sin(halfFovY), math.sin(halfFovX));
      expect(c.distance, closeTo(radius / minSin * 1.35, 1e-6));
    });

    test('resetView restores the captured pose', () {
      final c = _makeController(
        pivot: vm.Vector3(0, 1, 0),
        yaw: 0.2,
        pitch: 0.1,
        distance: 6,
      );
      c.captureResetPose();
      c.orbitBy(1, 0.5);
      c.panBy(100, 50);
      c.zoomBy(200);
      c.beginLook();
      c.look(50, 20);

      c.resetView();
      expect(c.pivot, vm.Vector3(0, 1, 0));
      expect(c.yaw, closeTo(0.2, 1e-9));
      expect(c.pitch, closeTo(0.1, 1e-9));
      expect(c.distance, closeTo(6, 1e-9));
      expect(c.isLooking, isFalse);
    });

    test('update writes the camera node transform', () {
      final c = _makeController(
        pivot: vm.Vector3(0, 1, 0),
        yaw: 0.3,
        pitch: 0.2,
        distance: 5,
      );
      c.update(0);
      final node = c.node;
      expect((node.position - c.eye).length, closeTo(0, 1e-6));
      expect(node.forward.dot(c.forward), closeTo(1, 1e-6));
    });
  });
}
