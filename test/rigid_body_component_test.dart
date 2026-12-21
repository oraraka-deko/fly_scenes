// ignore_for_file: invalid_use_of_internal_member

import 'dart:typed_data';

import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_scene/scene.dart' show MeshData, Node;
import 'package:flutter_scene_box3d/flutter_scene_box3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'package:fly_scenes/components/rigid_body_component.dart';

void main() {
  setUpAll(Box3dPhysicsWorld.ensureInitialized);

  test('Rigid Body derives an automatic box collider from node bounds', () {
    final bounds = vm.Aabb3.minMax(vm.Vector3.zero(), vm.Vector3(2, 4, 6));
    final node = _NodeWithBounds(bounds);
    node.scale = vm.Vector3(2, 0.5, 1.5);

    final component = RigidBodyComponent.forNode(node);

    expect(component.bodyType, physics.BodyType.dynamic_);
    expect(component.halfExtents, vm.Vector3(2, 1, 4.5));
    expect(component.colliderCenter, vm.Vector3(2, 1, 4.5));
    expect(component.radius, 1);
    expect(component.halfHeight, 0.05);
  });

  test('physics bodies and colliders exist only while physics is active', () {
    final node = Node();
    final component = RigidBodyComponent();
    node.addComponent(component);

    expect(node.getComponent<physics.RigidBody>(), isNull);
    expect(node.getComponents<physics.Collider>(), isEmpty);

    for (final managedComponent
        in node.getComponents<RigidBodyComponent>().toList()) {
      managedComponent.setPhysicsActive(true);
    }
    expect(
      node.getComponent<physics.RigidBody>()?.type,
      physics.BodyType.dynamic_,
    );
    expect(
      node.getComponent<physics.Collider>()?.shape,
      isA<physics.BoxShape>(),
    );

    component.halfExtents = vm.Vector3(1, 2, 3);
    final collider = node.getComponent<physics.Collider>()!;
    expect(
      (collider.shape as physics.BoxShape).halfExtents,
      vm.Vector3(1, 2, 3),
    );

    component.colliderCenter = vm.Vector3(-1, 0.5, 2);
    expect(collider.localPose.getTranslation(), vm.Vector3(-1, 0.5, 2));

    component.colliderShape = RigidBodyColliderShape.sphere;
    component.radius = 0.75;
    expect((collider.shape as physics.SphereShape).radius, 0.75);
    component.radius = 1;
    expect((collider.shape as physics.SphereShape).radius, 1);

    component.colliderShape = RigidBodyColliderShape.capsule;
    component.halfHeight = 1.25;
    final capsule = collider.shape as physics.CapsuleShape;
    expect(capsule.radius, 1);
    expect(capsule.halfHeight, 1.25);

    final clone = component.cloneFor(Node())! as RigidBodyComponent;
    expect(clone.colliderShape, RigidBodyColliderShape.capsule);
    expect(clone.colliderCenter, vm.Vector3(-1, 0.5, 2));
    expect(clone.radius, 1);
    expect(clone.halfHeight, 1.25);

    for (final managedComponent
        in node.getComponents<RigidBodyComponent>().toList()) {
      managedComponent.setPhysicsActive(false);
    }
    expect(node.getComponent<physics.RigidBody>(), isNull);
    expect(node.getComponents<physics.Collider>(), isEmpty);

    node.removeComponent(component);
  });

  test('custom mesh colliders use the scaled model convex hull', () {
    final node = _NodeWithMeshData();
    final component = RigidBodyComponent(
      colliderShape: RigidBodyColliderShape.customMesh,
      meshScale: vm.Vector3(1, 2, 1),
    )..setPhysicsActive(true);
    node.addComponent(component);

    final collider = node.getComponent<physics.Collider>()!;
    var hull = collider.shape as physics.ConvexHullShape;
    var yValues = [
      for (var index = 1; index < hull.points.length; index += 3)
        hull.points[index],
    ];
    expect(yValues.reduce((a, b) => a < b ? a : b), -4);
    expect(yValues.reduce((a, b) => a > b ? a : b), 4);

    component.meshScale = vm.Vector3.all(1);
    hull = collider.shape as physics.ConvexHullShape;
    yValues = [
      for (var index = 1; index < hull.points.length; index += 3)
        hull.points[index],
    ];
    expect(yValues.reduce((a, b) => a < b ? a : b), -2);
    expect(yValues.reduce((a, b) => a > b ? a : b), 2);

    final clone = component.cloneFor(Node())! as RigidBodyComponent;
    expect(clone.colliderShape, RigidBodyColliderShape.customMesh);
    expect(clone.meshScale, vm.Vector3.all(1));

    component.setPhysicsActive(false);
    node.removeComponent(component);
  });

  test('an active body falls and collides with a fixed box floor', () {
    final root = Node();
    final world = physics.PhysicsWorld(
      Box3dPhysicsWorld(gravity: vm.Vector3(0, -10, 0)),
    );
    root.addComponent(world);
    world.mount();
    addTearDown(world.simulation.dispose);

    final floor = Node(
      localTransform: vm.Matrix4.translation(vm.Vector3(0, -0.5, 0)),
    );
    root.add(floor);
    final floorBody = physics.RigidBody(type: physics.BodyType.fixed);
    floor.addComponent(floorBody);
    floorBody.mount();
    final floorCollider = physics.Collider(
      shape: physics.BoxShape(halfExtents: vm.Vector3(10, 0.5, 10)),
    );
    floor.addComponent(floorCollider);
    floorCollider.mount();

    final node = Node(
      localTransform: vm.Matrix4.translation(vm.Vector3(0, 3, 0)),
    );
    root.add(node);
    final component = RigidBodyComponent(halfExtents: vm.Vector3.all(0.5))
      ..setPhysicsActive(true);
    node.addComponent(component);
    final body = node.getComponent<physics.RigidBody>()!;
    final collider = node.getComponent<physics.Collider>()!;
    body.mount();
    collider.mount();

    for (var i = 0; i < 240; i++) {
      world.step(1 / 60);
    }
    world.interpolateTransforms(1);

    expect(node.globalTransform.getTranslation().y, closeTo(0.5, 0.1));
  });
}

final class _NodeWithBounds extends Node {
  _NodeWithBounds(this.bounds);

  final vm.Aabb3 bounds;

  @override
  vm.Aabb3? get combinedLocalBounds => bounds;
}

final class _NodeWithMeshData extends Node {
  @override
  Iterable<Node> get meshNodes => [this];

  @override
  MeshData extractMeshData({vm.Matrix4? transform}) {
    final data = MeshData(
      positions: Float32List.fromList([
        -1,
        -2,
        -3,
        1,
        -2,
        -3,
        0,
        2,
        -3,
        0,
        0,
        3,
      ]),
      vertexCount: 4,
      indices: [0, 1, 2, 0, 3, 1, 0, 2, 3, 1, 3, 2],
    );
    return transform == null ? data : data.transformed(transform);
  }
}
