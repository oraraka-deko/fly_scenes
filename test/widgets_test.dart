import 'package:material_ui/material_ui.dart' hide Animation;
import 'package:flutter_scene/scene.dart' show Animation, CameraComponent, Node;
import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/controllers/animation_playback_controller.dart';
import 'package:fly_scenes/controllers/transform_editor_controller.dart';
import 'package:fly_scenes/gizmo/gizmo.dart';
import 'package:fly_scenes/widgets/animation_bar.dart';
import 'package:fly_scenes/controllers/scene_selection.dart';
import 'package:fly_scenes/components/character_controller_component.dart';
import 'package:fly_scenes/components/rigid_body_component.dart';
import 'package:fly_scenes/models/node_managing_model.dart';
import 'package:fly_scenes/widgets/open_model_bar.dart';
import 'package:fly_scenes/widgets/outliner_panel.dart';
import 'package:fly_scenes/widgets/transform_panel.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: ThemeData.dark(),
  home: Scaffold(body: child),
);

const _names = ['Idle', 'Walk', 'Run'];

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  testWidgets('AnimationExplorer slider changes controller speed', (
    tester,
  ) async {
    final controller = AnimationPlaybackController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(
        AnimationExplorer(
          controller: controller,
          animationNames: _names,
          selectedAnimation: 'Idle',
          onAnimationSelected: (_) {},
        ),
      ),
    );

    expect(controller.speed, 1.0);
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('animation-speed-slider')),
    );
    slider.onChanged!(2.5);
    await tester.pump();
    expect(controller.speed, closeTo(2.5, 1e-9));
    expect(_textOf(tester, 'animation-speed-label'), '2.5×');
  });

  testWidgets('AnimationExplorer playback and speed controls work', (
    tester,
  ) async {
    final controller = AnimationPlaybackController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(
        AnimationExplorer(
          controller: controller,
          animationNames: _names,
          selectedAnimation: 'Idle',
          onAnimationSelected: (_) {},
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('animation-play-pause')));
    await tester.pump();
    expect(controller.paused, isTrue);

    await tester.tap(find.byKey(const ValueKey('animation-play-pause')));
    await tester.pump();
    expect(controller.paused, isFalse);

    await tester.tap(find.byKey(const ValueKey('animation-stop')));
    await tester.pump();
    expect(controller.paused, isTrue);

    controller.setSpeed(3.0);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('animation-speed-reset')));
    await tester.pump();
    expect(controller.speed, AnimationPlaybackController.defaultSpeed);
  });

  testWidgets('AnimationExplorer selects an animation', (tester) async {
    String? selected;
    final controller = AnimationPlaybackController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _wrap(
        AnimationExplorer(
          controller: controller,
          animationNames: _names,
          selectedAnimation: 'Idle',
          onAnimationSelected: (v) => selected = v,
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('animation-item-Run')));
    await tester.pump();
    expect(selected, 'Run');
  });

  testWidgets('OpenModelBar reports the file and starts a load', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      _wrap(
        OpenModelBar(
          fileName: 'hero.glb',
          animationCount: 3,
          busy: false,
          onOpen: () => opened++,
        ),
      ),
    );
    expect(find.text('3 animations'), findsOneWidget);
    expect(find.text('hero.glb'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('open-model')));
    await tester.pump();
    expect(opened, 1);
  });

  testWidgets('OpenModelBar shows a load error and ignores taps while busy', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      _wrap(
        OpenModelBar(
          fileName: 'hero.glb',
          animationCount: 0,
          busy: true,
          onOpen: () => opened++,
          error: 'Choose a .glb or .gltf file',
        ),
      ),
    );
    expect(find.text('No animations'), findsNothing);
    expect(find.text('0 animations'), findsOneWidget);
    expect(find.text('Choose a .glb or .gltf file'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('open-model')));
    await tester.pump();
    expect(opened, 0);
  });

  testWidgets('TransformPanel readouts follow the editor', (tester) async {
    final rig = Node();
    final editor = TransformEditorController(rig);
    addTearDown(editor.dispose);
    await tester.pumpWidget(_wrap(TransformPanel(controller: editor)));

    expect(find.byKey(const ValueKey('transform-pos-x')), findsOneWidget);

    editor.setPosition(vm.Vector3(1.25, -2, 3.5));
    await tester.pump();
    expect(_textOf(tester, 'transform-pos-x'), '1.25');
    expect(_textOf(tester, 'transform-pos-y'), '-2.00');
    expect(_textOf(tester, 'transform-pos-z'), '3.50');

    editor.rotateByLocalAxis(1, 3.141592653589793 / 2);
    await tester.pump();
    expect(double.parse(_textOf(tester, 'transform-rot-y')), closeTo(90, 0.1));

    editor.mode = GizmoMode.rotate;
    await tester.pump();
    expect(find.byKey(const ValueKey('transform-mode-rotate')), findsOneWidget);

    editor.scaleAxis(2, 3);
    await tester.pump();
    expect(_textOf(tester, 'transform-scale-z'), '3.00');

    await tester.tap(find.byKey(const ValueKey('transform-reset')));
    await tester.pump();
    expect(editor.position, vm.Vector3.zero());
    expect(editor.scale, vm.Vector3(1, 1, 1));
    expect(_textOf(tester, 'transform-pos-x'), '0.00');
    expect(_textOf(tester, 'transform-scale-x'), '1.00');
  });

  testWidgets('TransformPanel mode buttons set the editor mode', (
    tester,
  ) async {
    final rig = Node();
    final editor = TransformEditorController(rig);
    addTearDown(editor.dispose);
    await tester.pumpWidget(_wrap(TransformPanel(controller: editor)));

    await tester.tap(find.byKey(const ValueKey('transform-mode-rotate')));
    await tester.pump();
    expect(editor.mode, GizmoMode.rotate);

    await tester.tap(find.byKey(const ValueKey('transform-mode-scale')));
    await tester.pump();
    expect(editor.mode, GizmoMode.scale);
  });

  testWidgets('Components tab searches and attaches a component to its node', (
    tester,
  ) async {
    final node = Node(name: 'Selected');
    final model = NodeManagingModel(node);
    addTearDown(model.dispose);
    await tester.pumpWidget(
      _wrap(TransformPanel(controller: null, nodeModel: model)),
    );

    await tester.tap(find.text('Components'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('components-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('component-search')),
      'cam',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('component-option-Camera')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('component-option-Camera')));
    await tester.pumpAndSettle();

    expect(node.getComponents<CameraComponent>(), hasLength(1));
    expect(model.components, hasLength(1));
    expect(find.text('CameraComponent'), findsOneWidget);
  });

  testWidgets('Character Controller settings and component actions work', (
    tester,
  ) async {
    final node = Node(name: 'Character');
    node.addParsedAnimation(Animation(name: 'Walk'));
    final model = NodeManagingModel(node);
    addTearDown(model.dispose);
    await tester.pumpWidget(
      _wrap(TransformPanel(controller: null, nodeModel: model)),
    );

    await tester.tap(find.text('Components'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('components-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('component-search')),
      'character',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('component-option-Character Controller')),
    );
    await tester.pumpAndSettle();

    final controller = node.getComponent<CharacterControllerComponent>()!;
    expect(controller.walkSpeed, 4);
    expect(controller.runSpeed, 7);
    expect(controller.enableJump, isTrue);
    expect(controller.enableRunning, isTrue);
    expect(controller.animationOptions.map((option) => option.label), ['Walk']);
    await tester.tap(find.byKey(const ValueKey('component-expand-0')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('character-walk-animation')),
      findsOneWidget,
    );
    final walkAnimation = find.byKey(
      const ValueKey('character-walk-animation'),
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(walkAnimation);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walk').last);
    await tester.pumpAndSettle();
    expect(controller.walkAnimation, 'Walk');

    final walkSpeed = tester.widget<Slider>(
      find.byKey(const ValueKey('character-walk-speed')),
    );
    walkSpeed.onChanged!(5);
    await tester.pump();
    expect(controller.walkSpeed, 5);

    final enabled = tester.widget<Checkbox>(
      find.byKey(const ValueKey('component-enabled-0')),
    );
    enabled.onChanged!(false);
    await tester.pump();
    expect(controller.enabled, isFalse);

    await tester.drag(find.byType(ListView).last, const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('component-delete-0')),
    );
    await tester.tap(find.byKey(const ValueKey('component-delete-0')));
    await tester.pumpAndSettle();
    expect(node.getComponents<CharacterControllerComponent>(), isEmpty);
    expect(model.components, isEmpty);
  });

  testWidgets('Rigid Body can be added and configured on a selected node', (
    tester,
  ) async {
    final node = _NodeWithMesh(name: 'Box');
    final model = NodeManagingModel(node);
    addTearDown(model.dispose);
    await tester.pumpWidget(
      _wrap(TransformPanel(controller: null, nodeModel: model)),
    );

    await tester.tap(find.text('Components'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('components-add')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('component-search')),
      'rigid',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('component-option-Rigid Body')));
    await tester.pumpAndSettle();

    final rigidBody = node.getComponent<RigidBodyComponent>()!;
    expect(rigidBody.bodyType, physics.BodyType.dynamic_);
    expect(rigidBody.halfExtents, vm.Vector3.all(0.5));
    expect(rigidBody.previewCollider, isFalse);
    expect(find.text('Rigid Body'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('component-expand-0')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('rigid-body-type')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fixed').last);
    await tester.pumpAndSettle();
    expect(rigidBody.bodyType, physics.BodyType.fixed);

    await tester.enterText(
      find.byKey(const ValueKey('rigid-body-half-extent-0')),
      '2',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(rigidBody.halfExtents.x, 2);

    await tester.tap(find.byKey(const ValueKey('rigid-body-collider-shape')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sphere').last);
    await tester.pumpAndSettle();
    expect(rigidBody.colliderShape, RigidBodyColliderShape.sphere);

    await tester.enterText(
      find.byKey(const ValueKey('rigid-body-radius')),
      '0.8',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(rigidBody.radius, 0.8);

    await tester.tap(find.byKey(const ValueKey('rigid-body-collider-shape')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom mesh').last);
    await tester.pumpAndSettle();
    expect(rigidBody.colliderShape, RigidBodyColliderShape.customMesh);

    await tester.enterText(
      find.byKey(const ValueKey('rigid-body-mesh-scale-1')),
      '1.5',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(rigidBody.meshScale.y, 1.5);

    await tester.enterText(
      find.byKey(const ValueKey('rigid-body-center-0')),
      '-1.25',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(rigidBody.colliderCenter.x, -1.25);

    final preview = tester.widget<Checkbox>(
      find.byKey(const ValueKey('rigid-body-preview-collider')),
    );
    preview.onChanged!(true);
    await tester.pumpAndSettle();
    expect(rigidBody.previewCollider, isTrue);

    final gravity = tester.widget<Checkbox>(
      find.byKey(const ValueKey('rigid-body-use-gravity')),
    );
    gravity.onChanged!(false);
    await tester.pump();
    expect(rigidBody.useGravity, isFalse);

    final enabled = tester.widget<Checkbox>(
      find.byKey(const ValueKey('component-enabled-0')),
    );
    enabled.onChanged!(false);
    await tester.pump();
    expect(rigidBody.enabled, isFalse);

    await tester.drag(find.byType(ListView).last, const Offset(0, 500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('component-delete-0')),
    );
    await tester.tap(find.byKey(const ValueKey('component-delete-0')));
    await tester.pumpAndSettle();
    expect(node.getComponent<RigidBodyComponent>(), isNull);
    expect(model.components, isEmpty);
  });

  testWidgets('Outliner menu renames and deletes a model row', (tester) async {
    final selection = SceneSelectionController();
    addTearDown(selection.dispose);
    final model = Node(name: 'Hero.glb');
    Node? renamed;
    Node? deleted;
    await tester.pumpWidget(
      _wrap(
        OutlinerPanel(
          selection: selection,
          roots: [model],
          groups: const {},
          models: {model},
          isProtected: (_) => false,
          onRename: (node) => renamed = node,
          onDeleteNode: (node) => deleted = node,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Object menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(renamed, same(model));

    await tester.tap(find.byTooltip('Object menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(deleted, same(model));
  });

  testWidgets('Outliner create menu opens models and adds 3D objects', (
    tester,
  ) async {
    final selection = SceneSelectionController();
    addTearDown(selection.dispose);
    final created = <OutlinerCreateAction>[];
    await tester.pumpWidget(
      _wrap(
        OutlinerPanel(
          selection: selection,
          roots: const [],
          groups: const {},
          models: const {},
          isProtected: (_) => false,
          onCreate: created.add,
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('outliner-create')));
    await tester.pumpAndSettle();
    expect(find.text('Open Model...'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('create-3d-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-cube')));
    await tester.pumpAndSettle();
    expect(created, [OutlinerCreateAction.cube]);
  });

  testWidgets('TransformPanel is disabled without an editor', (tester) async {
    await tester.pumpWidget(_wrap(const TransformPanel(controller: null)));
    expect(find.byKey(const ValueKey('transform-disabled')), findsOneWidget);
    expect(find.byKey(const ValueKey('transform-reset')), findsNothing);
  });
}

final class _NodeWithMesh extends Node {
  _NodeWithMesh({required super.name});

  @override
  Iterable<Node> get meshNodes => [this];
}
