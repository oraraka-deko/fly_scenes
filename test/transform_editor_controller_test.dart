import 'dart:math' as math;

import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/controllers/transform_editor_controller.dart';
import 'package:fly_scenes/gizmo/gizmo.dart';

void main() {
  group('TransformEditorController', () {
    late Node rig;
    late TransformEditorController controller;

    setUp(() {
      rig = Node(name: 'rig');
      controller = TransformEditorController(rig);
    });

    tearDown(() => controller.dispose());

    test('starts at identity', () {
      expect(controller.mode, GizmoMode.move);
      expect(controller.position, vm.Vector3.zero());
      expect(controller.rotationDegrees.x, closeTo(0, 1e-9));
      expect(controller.rotationDegrees.y, closeTo(0, 1e-9));
      expect(controller.rotationDegrees.z, closeTo(0, 1e-9));
      expect(controller.scale, vm.Vector3(1, 1, 1));
    });

    test('setPosition and translateBy write the rig node', () {
      var notified = 0;
      controller.addListener(() => notified++);
      controller.setPosition(vm.Vector3(1, 2, 3));
      expect(rig.position, vm.Vector3(1, 2, 3));
      controller.translateBy(vm.Vector3(0.5, -1, 2));
      expect(rig.position.x, closeTo(1.5, 1e-9));
      expect(rig.position.y, closeTo(1, 1e-9));
      expect(rig.position.z, closeTo(5, 1e-9));
      expect(notified, 2);
    });

    test('rotateByLocalAxis composes locally and preserves position/scale', () {
      controller.setPosition(vm.Vector3(1, 2, 3));
      controller.scaleUniform(2);

      controller.rotateByLocalAxis(2, math.pi / 2);
      final deg = controller.rotationDegrees;
      expect(deg.x, closeTo(0, 1e-3));
      expect(deg.y, closeTo(0, 1e-3));
      expect(deg.z, closeTo(90, 1e-3));
      expect(controller.position, vm.Vector3(1, 2, 3));
      expect(controller.scale.x, closeTo(2, 1e-9));

      // Post-multiplying rotates about the local axis (order matters):
      // q_new = q_z90 * q_x90.
      controller.rotateByLocalAxis(0, math.pi / 2);
      final expected = vm.Quaternion.axisAngle(vm.Vector3(0, 0, 1), math.pi / 2) *
          vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), math.pi / 2);
      final actual = rig.rotation;
      expect(actual.dot(expected).abs(), closeTo(1.0, 1e-5));
    });

    test('rotationDegrees reflects a single Y rotation', () {
      controller.rotateByLocalAxis(1, math.pi / 2);
      final deg = controller.rotationDegrees;
      expect(deg.x, closeTo(0, 0.05));
      expect(deg.y, closeTo(90, 0.05));
      expect(deg.z, closeTo(0, 0.05));
    });

    test('scaleAxis clamps each axis to 0.05..100 and leaves others alone', () {
      controller.scaleAxis(0, 0.0001);
      expect(controller.scale.x, closeTo(0.05, 1e-9));
      expect(controller.scale.y, closeTo(1, 1e-9));
      expect(controller.scale.z, closeTo(1, 1e-9));

      controller.scaleAxis(0, 1e9);
      expect(controller.scale.x, closeTo(100, 1e-9));

      controller.scaleAxis(1, -3);
      expect(controller.scale.y, closeTo(0.05, 1e-9));
      expect(controller.scale.x, closeTo(100, 1e-9));

      controller.scaleAxis(2, 2);
      expect(controller.scale.z, closeTo(2, 1e-9));
    });

    test('scaleUniform clamps uniformly and never goes non-positive', () {
      controller.scaleUniform(2);
      expect(controller.scale, vm.Vector3(2, 2, 2));

      controller.scaleUniform(0.00001);
      expect(controller.scale.x, closeTo(0.05, 1e-9));
      expect(controller.scale.y, closeTo(0.05, 1e-9));
      expect(controller.scale.z, closeTo(0.05, 1e-9));

      controller.scaleUniform(1e9);
      expect(controller.scale.x, closeTo(100, 1e-9));
      expect(controller.scale.y, closeTo(100, 1e-9));
      expect(controller.scale.z, closeTo(100, 1e-9));

      controller.scaleUniform(-4);
      expect(controller.scale.x, greaterThan(0));
      expect(controller.scale.x, closeTo(0.05, 1e-6));
    });

    test('reset restores identity', () {
      controller.setPosition(vm.Vector3(4, 5, 6));
      controller.rotateByLocalAxis(1, 1.2);
      controller.scaleAxis(2, 3);
      controller.reset();

      expect(controller.position, vm.Vector3.zero());
      expect(controller.rotationDegrees.length, closeTo(0, 1e-6));
      expect(controller.scale, vm.Vector3(1, 1, 1));
      expect(rig.position, vm.Vector3.zero());
      expect(rig.scale, vm.Vector3(1, 1, 1));
    });

    test('mode setter notifies only on change', () {
      var notified = 0;
      controller.addListener(() => notified++);
      controller.mode = GizmoMode.rotate;
      controller.mode = GizmoMode.rotate;
      expect(controller.mode, GizmoMode.rotate);
      expect(notified, 1);
    });
  });
}
