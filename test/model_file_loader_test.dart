import 'dart:io';

import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_scenes/model_file_loader.dart';

void main() {
  test('animation labels fill blanks and disambiguate duplicates', () {
    expect(uniqueAnimationLabels(['Idle', '', 'Idle', '  walk  ']), [
      'Idle',
      'Animation 1',
      'Idle (2)',
      'walk',
    ]);
  });

  test('listed clips stay paired with the node animations', () {
    final node = Node();
    node.addParsedAnimation(Animation(name: 'Run'));
    node.addParsedAnimation(Animation(name: 'Idle'));
    node.addParsedAnimation(Animation(name: 'Idle'));

    final entries = listModelAnimations(node);
    expect(entries.map((entry) => entry.label), ['Run', 'Idle', 'Idle (2)']);
    expect(
      preferredAnimation(entries)!.animation,
      same(node.parsedAnimations[1]),
    );
    expect(entries[2].animation, same(node.parsedAnimations[2]));
  });

  test('a model with no Idle clip starts on the first one', () {
    final entries = [
      ModelAnimationEntry(
        label: 'Walk',
        animation: Animation(name: 'Walk'),
      ),
      ModelAnimationEntry(
        label: 'Run',
        animation: Animation(name: 'Run'),
      ),
    ];
    expect(preferredAnimation(entries)!.label, 'Walk');
    expect(preferredAnimation(const []), isNull);
  });

  test('gltf resource paths resolve next to the model', () {
    final separator = Platform.pathSeparator;
    final gltf =
        '${Directory.systemTemp.path}${separator}models${separator}hero.gltf';
    final texture = resolveGltfResourcePath(gltf, 'textures/a.png');
    expect(
      texture,
      '${Directory.systemTemp.path}${separator}models${separator}textures${separator}a.png',
    );
    final shared = resolveGltfResourcePath(gltf, '../shared/buffer.bin');
    expect(
      shared,
      '${Directory.systemTemp.path}${separator}shared${separator}buffer.bin',
    );
    expect(
      () => resolveGltfResourcePath(gltf, 'https://example.com/a.png'),
      throwsFormatException,
    );
  });

  test('unknown model extensions are rejected before reading', () {
    expect(() => loadModelFromPath('mesh.obj'), throwsFormatException);
  });
}
