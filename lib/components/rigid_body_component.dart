import 'dart:math' as math;

import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_scene/scene.dart' show Component, MeshData, Node;
import 'package:vector_math/vector_math.dart' as vm;

enum RigidBodyColliderShape { box, sphere, capsule, customMesh }

class RigidBodyComponent extends Component {
  RigidBodyComponent({
    vm.Vector3? halfExtents,
    vm.Vector3? colliderCenter,
    RigidBodyColliderShape colliderShape = RigidBodyColliderShape.box,
    double radius = 0.5,
    double halfHeight = 0.5,
    vm.Vector3? meshScale,
  })
    : _halfExtents = _positiveHalfExtents(halfExtents ?? vm.Vector3.all(0.5)),
      _colliderCenter = (colliderCenter ?? vm.Vector3.zero()).clone(),
      _radius = _positiveDimension(radius),
      _halfHeight = _positiveDimension(halfHeight),
      _meshScale = _positiveHalfExtents(meshScale ?? vm.Vector3.all(1)) {
    this.colliderShape = colliderShape;
  }

  factory RigidBodyComponent.forNode(Node node) {
    final bounds = node.combinedLocalBounds;
    if (bounds == null) return RigidBodyComponent();

    final size = bounds.max - bounds.min;
    final scale = node.scale;
    final halfExtents = vm.Vector3(
      size.x * scale.x.abs() / 2,
      size.y * scale.y.abs() / 2,
      size.z * scale.z.abs() / 2,
    );
    final sphereRadius = math.min(
      halfExtents.x,
      math.min(halfExtents.y, halfExtents.z),
    );
    final capsuleRadius = math.min(halfExtents.x, halfExtents.z);
    return RigidBodyComponent(
      halfExtents: halfExtents,
      colliderCenter: vm.Vector3(
        bounds.center.x * scale.x,
        bounds.center.y * scale.y,
        bounds.center.z * scale.z,
      ),
      radius: sphereRadius,
      halfHeight: math.max(0.05, halfExtents.y - capsuleRadius),
    );
  }

  physics.BodyType _bodyType = physics.BodyType.dynamic_;
  bool _useGravity = true;
  bool previewCollider = false;
  vm.Vector3 _halfExtents;
  vm.Vector3 _colliderCenter;
  RigidBodyColliderShape _colliderShape = RigidBodyColliderShape.box;
  double _radius;
  double _halfHeight;
  vm.Vector3 _meshScale;
  physics.RigidBody? _body;
  physics.Collider? _collider;
  bool _physicsActive = false;

  physics.BodyType get bodyType => _bodyType;
  set bodyType(physics.BodyType value) {
    _bodyType = value;
    _body?.type = value;
  }

  bool get useGravity => _useGravity;
  set useGravity(bool value) {
    _useGravity = value;
    _body?.useGravity = value;
  }

  vm.Vector3 get halfExtents => _halfExtents.clone();
  set halfExtents(vm.Vector3 value) {
    _halfExtents = _positiveHalfExtents(value);
    _updateColliderShape();
  }

  vm.Vector3 get colliderCenter => _colliderCenter.clone();
  set colliderCenter(vm.Vector3 value) {
    _colliderCenter = value.clone();
    _collider?.localPose = vm.Matrix4.translation(_colliderCenter);
  }

  RigidBodyColliderShape get colliderShape => _colliderShape;
  set colliderShape(RigidBodyColliderShape value) {
    if (_colliderShape == value) return;
    _colliderShape = value;
    _updateColliderShape();
  }

  double get radius => _radius;
  set radius(double value) {
    _radius = _positiveDimension(value);
    _updateColliderShape();
  }

  double get halfHeight => _halfHeight;
  set halfHeight(double value) {
    _halfHeight = _positiveDimension(value);
    _updateColliderShape();
  }

  vm.Vector3 get meshScale => _meshScale.clone();
  set meshScale(vm.Vector3 value) {
    _meshScale = _positiveHalfExtents(value);
    _updateColliderShape();
  }

  MeshData get colliderMeshData {
    final nodeScale = node.scale;
    final scale = vm.Vector3(
      nodeScale.x * _meshScale.x,
      nodeScale.y * _meshScale.y,
      nodeScale.z * _meshScale.z,
    );
    return node.extractMeshData(transform: vm.Matrix4.diagonal3(scale));
  }

  @override
  void onAttach() => _syncPhysicsComponents();

  @override
  void onDetach() => _detachPhysicsComponents();

  @override
  Component? cloneFor(Node cloneOwner) =>
      RigidBodyComponent(
          halfExtents: halfExtents,
          colliderCenter: colliderCenter,
          colliderShape: colliderShape,
          radius: radius,
          halfHeight: halfHeight,
          meshScale: meshScale,
        )
        ..bodyType = bodyType
        ..useGravity = useGravity
        ..previewCollider = previewCollider;

  void setPhysicsActive(bool active) {
    if (_physicsActive == active) return;
    _physicsActive = active;
    _syncPhysicsComponents();
  }

  void setInspectorEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    _syncPhysicsComponents();
  }

  void _syncPhysicsComponents() {
    if (!isAttached) return;
    if (!_physicsActive || !enabled) {
      _detachPhysicsComponents();
      return;
    }
    if (_body != null) return;

    final body = physics.RigidBody(type: bodyType, useGravity: useGravity);
    final collider = physics.Collider(
      shape: _createColliderShape(),
      localPose: vm.Matrix4.translation(colliderCenter),
    );
    var attached = false;
    try {
      node.addComponent(body);
      node.addComponent(collider);
      _body = body;
      _collider = collider;
      attached = true;
    } finally {
      if (!attached) {
        if (collider.isAttached) node.removeComponent(collider);
        if (body.isAttached) node.removeComponent(body);
      }
    }
  }

  physics.Shape _createColliderShape() => switch (_colliderShape) {
    RigidBodyColliderShape.box => physics.BoxShape(halfExtents: halfExtents),
    RigidBodyColliderShape.sphere => physics.SphereShape(radius: radius),
    RigidBodyColliderShape.capsule => physics.CapsuleShape(
      radius: radius,
      halfHeight: halfHeight,
    ),
    RigidBodyColliderShape.customMesh => colliderMeshData.toConvexHullShape(),
  };

  void _updateColliderShape() {
    final collider = _collider;
    if (collider != null) collider.shape = _createColliderShape();
  }

  void _detachPhysicsComponents() {
    final collider = _collider;
    if (collider != null && collider.isAttached) {
      node.removeComponent(collider);
    }
    final body = _body;
    if (body != null && body.isAttached) {
      node.removeComponent(body);
    }
    _collider = null;
    _body = null;
  }
}

vm.Vector3 _positiveHalfExtents(vm.Vector3 value) => vm.Vector3(
  value.x.clamp(0.05, double.infinity).toDouble(),
  value.y.clamp(0.05, double.infinity).toDouble(),
  value.z.clamp(0.05, double.infinity).toDouble(),
);

double _positiveDimension(double value) =>
    value.clamp(0.05, double.infinity).toDouble();
