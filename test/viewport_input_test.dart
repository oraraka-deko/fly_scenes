import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Animation;
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/controllers/transform_editor_controller.dart';
import 'package:fly_scenes/controllers/viewport_camera_controller.dart';
import 'package:fly_scenes/gizmo/gizmo.dart';
import 'package:fly_scenes/widgets/viewport_input.dart';

const Size _size = Size(800, 600);

void main() {
  late Node rig;
  late TransformEditorController editor;
  late Node cameraNode;
  late ViewportCameraController controller;
  late PerspectiveCamera camera;
  late ValueNotifier<int> repaint;
  late int frameCalls;

  Future<void> pumpHarness(WidgetTester tester) async {
    rig = Node(name: 'rig');
    editor = TransformEditorController(rig);
    cameraNode = Node(name: 'camera');
    controller = ViewportCameraController(
      pivot: vm.Vector3.zero(),
      yaw: 0,
      pitch: 0,
      distance: 5,
    );
    cameraNode.addComponent(controller);
    controller.viewportSize = _size;
    controller.update(0);
    camera = PerspectiveCamera(
      position: vm.Vector3(0, 0, 5),
      target: vm.Vector3.zero(),
    );
    repaint = ValueNotifier<int>(0);
    frameCalls = 0;

    addTearDown(() {
      editor.dispose();
      repaint.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: _size.width,
              height: _size.height,
              child: ViewportInput(
                controller: controller,
                editor: editor,
                camera: camera,
                viewportSize: _size,
                repaint: repaint,
                onFrame: () => frameCalls++,
                child: const ColoredBox(color: Color(0xFF000000)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('W/E/R select tools and F calls onFrame', (tester) async {
    await pumpHarness(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(editor.mode, GizmoMode.rotate);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(editor.mode, GizmoMode.scale);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyW);
    await tester.pump();
    expect(editor.mode, GizmoMode.move);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pump();
    expect(frameCalls, 1);
  });

  testWidgets('dragging a gizmo handle edits the rig and not the camera', (
    tester,
  ) async {
    await pumpHarness(tester);
    final geometry = computeGizmoGeometry(
      camera: camera,
      viewportSize: _size,
      pivotWorld: vm.Vector3.zero(),
      axisX: vm.Vector3(1, 0, 0),
      axisY: vm.Vector3(0, 1, 0),
      axisZ: vm.Vector3(0, 0, 1),
      mode: GizmoMode.move,
    );
    final x = geometry.handleFor(GizmoHandle.axisX)!;

    final gesture = await tester.startGesture(
      x.end,
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(rig.position.x, greaterThan(0));
    expect(rig.position.y, closeTo(0, 1e-5));
    expect(rig.position.z, closeTo(0, 1e-5));
    expect(controller.yaw, 0);
    expect(controller.pivot.length, closeTo(0, 1e-6));
  });

  testWidgets('plain left drag orbits the camera', (tester) async {
    await pumpHarness(tester);
    final yawBefore = controller.yaw;
    final pitchBefore = controller.pitch;

    final gesture = await tester.startGesture(
      const Offset(80, 200),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pump();
    await gesture.moveBy(const Offset(60, 20));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(controller.yaw, isNot(yawBefore));
    expect(controller.pitch, isNot(pitchBefore));
  });

  testWidgets('RMB look keeps the eye fixed; W flies; release clears keys', (
    tester,
  ) async {
    await pumpHarness(tester);
    final eyeBefore = controller.eye;
    final gesture = await tester.startGesture(
      const Offset(200, 200),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    await tester.pump();
    expect(controller.isLooking, isTrue);

    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    expect(controller.yaw, closeTo(0.2, 1e-6));
    expect((controller.eye - eyeBefore).length, closeTo(0, 1e-4));

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyW);
    await tester.pump();
    final eyeBeforeFly = controller.eye;
    controller.update(0.1);
    expect((controller.eye - eyeBeforeFly).length, closeTo(0.3, 1e-4));

    await gesture.up();
    await tester.pump();
    expect(controller.isLooking, isFalse);
    final eyeAfterRelease = controller.eye;
    controller.update(0.1);
    expect((controller.eye - eyeAfterRelease).length, closeTo(0, 1e-6));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyW);
    await tester.pump();
  });

  testWidgets('wheel scroll zooms the camera', (tester) async {
    await pumpHarness(tester);
    final distanceBefore = controller.distance;
    await tester.sendEventToBinding(
      const PointerScrollEvent(
        position: Offset(300, 300),
        scrollDelta: Offset(0, -120),
      ),
    );
    await tester.pump();
    expect(controller.distance, lessThan(distanceBefore));
  });

  testWidgets('pinch out zooms in and pinch in zooms out', (tester) async {
    await pumpHarness(tester);
    final first = await tester.startGesture(
      const Offset(200, 300),
      pointer: 1,
      kind: PointerDeviceKind.touch,
    );
    final second = await tester.startGesture(
      const Offset(300, 300),
      pointer: 2,
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();

    await first.moveTo(const Offset(170, 300));
    await second.moveTo(const Offset(330, 300));
    await tester.pump();
    final zoomedInDistance = controller.distance;
    expect(zoomedInDistance, lessThan(5));

    await first.up();
    await second.up();
    await tester.pump();

    final third = await tester.startGesture(
      const Offset(200, 300),
      pointer: 3,
      kind: PointerDeviceKind.touch,
    );
    final fourth = await tester.startGesture(
      const Offset(300, 300),
      pointer: 4,
      kind: PointerDeviceKind.touch,
    );
    await tester.pump();

    await third.moveTo(const Offset(230, 300));
    await fourth.moveTo(const Offset(270, 300));
    await tester.pump();
    expect(controller.distance, greaterThan(zoomedInDistance));

    await third.up();
    await fourth.up();
    await tester.pump();
  });
}
