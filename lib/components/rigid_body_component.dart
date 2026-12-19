import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_scene/scene.dart' show Component, Node;
import 'package:vector_math/vector_math.dart' as vm;

class RigidBodyComponent extends Component {
  RigidBodyComponent({vm.Vector3? halfExtents, vm.Vector3? colliderCenter})
    : _halfExtents = _positiveHalfExtents(halfExtents ?? vm.Vector3.all(0.5)),
      _colliderCenter = (colliderCenter ?? vm.Vector3.zero()).clone();

  factory RigidBodyComponent.forNode(Node node) {
    final bounds = node.combinedLocalBounds;
    if (bounds == null) return RigidBodyComponent();

    final size = bounds.max - bounds.min;
    final scale = node.scale;
    return RigidBodyComponent(
      halfExtents: vm.Vector3(
        size.x * scale.x.abs() / 2,
        size.y * scale.y.abs() / 2,
        size.z * scale.z.abs() / 2,
      ),
      colliderCenter: vm.Vector3(
        bounds.center.x * scale.x,
        bounds.center.y * scale.y,
        bounds.center.z * scale.z,
      ),
    );
  }

  physics.BodyType _bodyType = physics.BodyType.dynamic_;
  bool _useGravity = true;
  bool previewCollider = false;
  vm.Vector3 _halfExtents;
  final vm.Vector3 _colliderCenter;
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
    final collider = _collider;
    if (collider != null) {
      collider.shape = physics.BoxShape(halfExtents: halfExtents);
    }
  }

  vm.Vector3 get colliderCenter => _colliderCenter.clone();

  @override
  void onAttach() => _syncPhysicsComponents();

  @override
  void onDetach() => _detachPhysicsComponents();

  @override
  Component? cloneFor(Node cloneOwner) =>
      RigidBodyComponent(
          halfExtents: halfExtents,
          colliderCenter: colliderCenter,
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
      shape: physics.BoxShape(halfExtents: halfExtents),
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
