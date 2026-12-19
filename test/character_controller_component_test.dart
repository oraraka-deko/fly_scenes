import 'dart:math' as math;

import 'package:flutter/services.dart' show PhysicalKeyboardKey;
import 'package:flutter_scene/scene.dart' show Animation, Node;
import 'package:flutter_scene_input/flutter_scene_input.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/components/character_controller_component.dart';
import 'package:fly_scenes/model_file_loader.dart';

void main() {
  test(
    'default character actions move and jump without animation selections',
    () {
      final input = InputSystem();
      final player = input.defaultPlayer;
      player.contexts.push(DefaultActions.character);

      final node = Node();
      node.addComponent(PlayerBinding(player));
      final controller = CharacterControllerComponent(groundPlaneHeight: 0);
      node.addComponent(controller);
      expect(controller.runtimeActive, isFalse);

      player.inject(PhysicalKeyboardKey.keyW.control, 1);
      player.inject(PhysicalKeyboardKey.shiftLeft.control, 1);
      input.advanceFrame(1 / 60);
      controller.update(1 / 60);

      expect(node.position.z, 0);
      expect(controller.velocity.z, 0);

      controller.setRuntimeActive(true);
      input.advanceFrame(1 / 60);
      controller.update(1 / 60);
      expect(controller.drivesAnimations, isFalse);
      expect(controller.velocity.z, lessThan(-1));
      expect(controller.velocity.z.abs(), greaterThan(0));

      player.inject(PhysicalKeyboardKey.space.control, 1);
      input.advanceFrame(1 / 60);
      controller.update(1 / 60);
      expect(controller.velocity.y, greaterThan(0));

      controller.setRuntimeActive(false);
      final positionWhenStopped = node.position;
      player.inject(PhysicalKeyboardKey.keyW.control, 1);
      input.advanceFrame(1 / 60);
      controller.update(1 / 60);
      expect(node.position, positionWhenStopped);
      expect(controller.velocity, vm.Vector3.zero());
    },
  );

  test('movement follows the character heading for all four directions', () {
    final cases = <(PhysicalKeyboardKey, double, double)>[
      (PhysicalKeyboardKey.keyW, -1, 0),
      (PhysicalKeyboardKey.keyS, 1, 0),
      (PhysicalKeyboardKey.keyA, 0, 1),
      (PhysicalKeyboardKey.keyD, 0, -1),
    ];

    for (final (key, expectedX, expectedZ) in cases) {
      final input = InputSystem();
      final player = input.defaultPlayer;
      player.contexts.push(DefaultActions.character);

      final node = Node()
        ..rotation = vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), math.pi / 2);
      node.addComponent(PlayerBinding(player));
      final controller = CharacterControllerComponent(
        groundPlaneHeight: 0,
        obstacleRadius: 0,
      );
      node.addComponent(controller);
      controller.setRuntimeActive(true);

      player.inject(key.control, 1);
      input.advanceFrame(1 / 60);
      controller.update(1 / 60);

      if (expectedX == 0) {
        expect(controller.velocity.x.abs(), lessThan(1e-6));
      } else {
        expect(controller.velocity.x * expectedX, greaterThan(0));
      }
      if (expectedZ == 0) {
        expect(controller.velocity.z.abs(), lessThan(1e-6));
      } else {
        expect(controller.velocity.z * expectedZ, greaterThan(0));
      }
    }
  });

  test('animation choices resolve from an animated ancestor', () {
    final animatedRoot = Node();
    animatedRoot.addParsedAnimation(Animation(name: 'Walk'));
    final character = Node();
    animatedRoot.add(character);

    final options = listModelAnimationsForNode(character);

    expect(options.map((option) => option.label), ['Walk']);
    expect(options.single.source, same(animatedRoot));
  });
}
