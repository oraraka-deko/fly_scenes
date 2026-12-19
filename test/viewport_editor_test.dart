import 'package:material_ui/material_ui.dart';
import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/controllers/scene_selection.dart';
import 'package:fly_scenes/controllers/transform_editor_controller.dart';
import 'package:fly_scenes/controllers/viewport_camera_controller.dart';
import 'package:fly_scenes/viewport/scene_outline.dart';
import 'package:fly_scenes/widgets/nav_gizmo.dart';

ViewportCameraController _camera() {
  final node = Node(name: 'camera');
  final controller = ViewportCameraController(
    pivot: vm.Vector3.zero(),
    yaw: 0.4,
    pitch: 0.3,
    distance: 5,
  );
  node.addComponent(controller);
  controller.viewportSize = const Size(800, 600);
  controller.update(0);
  return controller;
}

void main() {
  test('snapToSide parks the camera on the requested side of the pivot', () {
    final controller = _camera();

    controller.snapToSide(vm.Vector3(0, 0, -1));
    expect(controller.eye.z, lessThan(controller.pivot.z));
    expect(controller.forward.z, greaterThan(0.9));

    controller.snapToSide(vm.Vector3(0, 0, 1));
    expect(controller.eye.z, greaterThan(controller.pivot.z));
    expect(controller.forward.z, lessThan(-0.9));

    controller.snapToSide(vm.Vector3(1, 0, 0));
    expect(controller.eye.x, greaterThan(controller.pivot.x));
    expect(controller.forward.x, lessThan(-0.9));

    controller.snapToSide(vm.Vector3(0, 1, 0));
    expect(controller.eye.y, greaterThan(4));
    expect(controller.forward.y, lessThan(0));

    controller.snapToSide(vm.Vector3(0, -1, 0));
    expect(controller.eye.y, lessThan(-4));
    expect(controller.forward.y, greaterThan(0));
  });

  test('nav gizmo projects world axes into the view plane', () {
    final right = navAxisOffset(
      axis: vm.Vector3(1, 0, 0),
      cameraRight: vm.Vector3(1, 0, 0),
      cameraUp: vm.Vector3(0, 1, 0),
    );
    final up = navAxisOffset(
      axis: vm.Vector3(0, 1, 0),
      cameraRight: vm.Vector3(1, 0, 0),
      cameraUp: vm.Vector3(0, 1, 0),
    );
    expect(right.dx, closeTo(1, 1e-9));
    expect(right.dy, closeTo(0, 1e-9));
    expect(up.dx, closeTo(0, 1e-9));
    expect(up.dy, closeTo(1, 1e-9));
  });

  test('parent local delta follows a rotated parent', () {
    final parent = Node(name: 'parent');
    final child = Node(name: 'child');
    parent.rotation = vm.Quaternion.axisAngle(
      vm.Vector3(0, 1, 0),
      1.57079632679,
    );
    parent.add(child);
    final local = parentLocalDelta(child, vm.Vector3(1, 0, 0));
    expect(local.x, closeTo(0, 1e-6));
    expect(local.y, closeTo(0, 1e-6));
    expect(local.z.abs(), closeTo(1, 1e-6));
  });

  test('a gizmo drag moves every unlocked node in the group', () {
    final a = Node(name: 'a');
    final b = Node(name: 'b');
    final editor = TransformEditorController(a);
    editor.setGroup(a, [b]);
    editor.translateBy(vm.Vector3(2, 0, 0));
    expect(a.position.x, closeTo(2, 1e-9));
    expect(b.position.x, closeTo(2, 1e-9));

    editor.isNodeLocked = (node) => identical(node, b);
    editor.translateBy(vm.Vector3(1, 0, 0));
    expect(a.position.x, closeTo(3, 1e-9));
    expect(b.position.x, closeTo(2, 1e-9));
  });

  test('selection toggles, locks, and hides', () {
    final selection = SceneSelectionController();
    final parent = Node(name: 'Armature');
    final bone = Node(name: 'mixamorig:Hips')..isJoint = true;
    final mesh = Node(name: 'Body', mesh: null);
    parent.add(bone);
    parent.add(mesh);

    selection.select(mesh);
    selection.select(bone, additive: true);
    expect(selection.selected, [mesh, bone]);
    expect(mesh.highlightColor, isNotNull);

    selection.select(bone, additive: true);
    expect(selection.isSelected(bone), isFalse);

    selection.setLocked(mesh, true);
    expect(selection.isLocked(mesh), isTrue);
    expect(selection.isSelected(mesh), isFalse);
    selection.select(mesh);
    expect(selection.isSelected(mesh), isFalse);

    selection.setVisible(parent, false);
    expect(parent.visible, isFalse);

    selection.discardSubtree(parent);
    expect(selection.isLocked(mesh), isFalse);
    expect(mesh.highlightColor, isNull);
  });

  test('outline folds bones and names cameras', () {
    final camera = Node();
    camera.addComponent(
      CameraComponent(projection: PerspectiveProjection(fovRadiansY: 1)),
    );
    final arm = Node(name: 'Armature');
    final bone = Node(name: 'Hips')..isJoint = true;
    final tip = Node(name: 'Foot')..isJoint = true;
    arm.add(bone);
    bone.add(tip);
    final rows = buildOutlineRows(
      roots: [camera, arm],
      expanded: {},
      collapsed: {},
    );
    expect(rows.map((row) => row.label), ['Camera', 'Armature', 'Hips']);
    expect(rows.first.kind, OutlineKind.camera);
    expect(rows[1].kind, OutlineKind.armature);
    expect(rows[2].kind, OutlineKind.bone);
    expect(rows[2].expanded, isFalse);
  });
}
