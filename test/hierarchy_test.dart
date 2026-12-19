import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/viewport/hierarchy.dart';

void main() {
  test('unique names skip names already in use', () {
    expect(uniqueNodeName('Group', const ['Group']), 'Group 2');
    expect(uniqueNodeName('Group', const ['Group', 'Group 2']), 'Group 3');
    expect(uniqueNodeName('  ', const []), 'Object');
  });

  test('reparent keeps the world pose, then the child follows the parent', () {
    final world = Node(name: 'world');
    final parent = Node(name: 'parent')..position = vm.Vector3(0, 4, 0);
    world.add(parent);
    final child = Node(name: 'child')..position = vm.Vector3(1, 0, 0);
    parent.add(child);

    final before = child.globalTransform.getTranslation().clone();
    final group = Node(name: 'group');
    world.add(group);

    expect(
      reparentNode(
        node: child,
        parent: group,
        worldRoot: world,
        isProtected: (_) => false,
      ),
      isTrue,
    );
    final kept = child.globalTransform.getTranslation();
    expect(kept.x, closeTo(before.x, 1e-5));
    expect(kept.y, closeTo(before.y, 1e-5));
    expect(kept.z, closeTo(before.z, 1e-5));

    group.position = vm.Vector3(0, 0, 3);
    final followed = child.globalTransform.getTranslation();
    expect(followed.z, closeTo(before.z + 3, 1e-4));

    group.scale = vm.Vector3(2, 2, 2);
    final scaled = child.globalTransform.getTranslation();
    expect(scaled.x, closeTo(2, 1e-3));
    expect(scaled.y, closeTo(8, 1e-3));
    expect(scaled.z, closeTo(3, 1e-3));
  });

  test('reparent refuses cycles and protected nodes', () {
    final world = Node(name: 'world');
    final group = Node(name: 'group');
    final child = Node(name: 'child');
    world.add(group);
    group.add(child);
    final locked = Node(name: 'locked');
    world.add(locked);

    expect(
      reparentNode(
        node: group,
        parent: child,
        worldRoot: world,
        isProtected: (_) => false,
      ),
      isFalse,
    );
    expect(group.parent, same(world));

    expect(
      reparentNode(
        node: child,
        parent: locked,
        worldRoot: world,
        isProtected: (node) => identical(node, locked),
      ),
      isFalse,
    );
    expect(child.parent, same(group));
  });
}
