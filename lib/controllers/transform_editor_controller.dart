import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../gizmo/gizmo.dart';

/// Edits the model rig's local position, rotation and scale.
///
/// All mutations write the wrapped [rig] node directly and notify listeners so
/// the readout panel and the gizmo overlay stay in sync. The rig wrapper is a
/// plain [Node] that parents the imported model, so writing its transform never
/// touches the importer root or the animation channels.
class TransformEditorController extends ChangeNotifier {
  TransformEditorController(Node rig) : _active = rig, _group = [rig];

  Node _active;
  List<Node> _group;

  /// The node the gizmo axes and the numeric panel follow.
  Node get rig => _active;

  /// Every node a gizmo drag edits. The active node is always included.
  List<Node> get group => List.unmodifiable(_group);

  /// Nodes whose transforms a drag must leave alone.
  bool Function(Node node)? isNodeLocked;

  /// Points the gizmo at [primary] and drags [others] with it.
  void setGroup(Node primary, List<Node> others) {
    _active = primary;
    final nodes = <Node>[primary];
    for (final node in others) {
      if (!identical(node, primary)) nodes.add(node);
    }
    _group = nodes;
    notifyListeners();
  }

  static const double minScale = 0.05;
  static const double maxScale = 100.0;

  GizmoMode _mode = GizmoMode.move;

  /// Which gizmo tool is active. Defaults to [GizmoMode.move].
  GizmoMode get mode => _mode;
  set mode(GizmoMode value) {
    if (_mode == value) return;
    _mode = value;
    notifyListeners();
  }

  /// Rig position in parent (world, since the rig is a scene-root child) space.
  vm.Vector3 get position => rig.position;

  /// Rig rotation as XYZ Euler angles in degrees, derived from the node's
  /// quaternion so arbitrary rotations never accumulate wrap-around state.
  vm.Vector3 get rotationDegrees => eulerDegreesFromQuaternion(rig.rotation);

  /// Rig local scale.
  vm.Vector3 get scale => rig.scale;

  /// Rig world-space origin (the gizmo pivot, at the character's feet).
  vm.Vector3 get worldPosition => rig.globalTransform.getTranslation();

  /// Rig world-space local +X axis (gizmo X handle direction).
  vm.Vector3 get axisX => rig.right;

  /// Rig world-space local +Y axis (gizmo Y handle direction).
  vm.Vector3 get axisY => rig.up;

  /// Rig world-space local +Z axis (gizmo Z handle direction).
  vm.Vector3 get axisZ => rig.forward;

  /// Sets the active node's position. Locked nodes are left alone.
  void setPosition(vm.Vector3 value) {
    if (isNodeLocked?.call(rig) ?? false) return;
    rig.position = value.clone();
    notifyListeners();
  }

  /// Translates every unlocked node in the group by a world-space delta.
  void translateBy(vm.Vector3 worldDelta) {
    var changed = false;
    for (final node in _group) {
      if (isNodeLocked?.call(node) ?? false) continue;
      node.position = node.position + parentLocalDelta(node, worldDelta);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Rotates the rig around its own local axis (0 = X, 1 = Y, 2 = Z) by
  /// [radians]. The delta is post-multiplied onto the current quaternion so it
  /// is expressed in the model's local frame.
  void rotateByLocalAxis(int axis, double radians) {
    assert(axis >= 0 && axis <= 2);
    final unit = switch (axis) {
      0 => vm.Vector3(1, 0, 0),
      1 => vm.Vector3(0, 1, 0),
      _ => vm.Vector3(0, 0, 1),
    };
    final delta = vm.Quaternion.axisAngle(unit, radians);
    var changed = false;
    for (final node in _group) {
      if (isNodeLocked?.call(node) ?? false) continue;
      node.rotation = node.rotation * delta;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Multiplies one scale axis by [factor], clamping the resulting component
  /// to [minScale]..[maxScale].
  void scaleAxis(int axis, double factor) {
    assert(axis >= 0 && axis <= 2);
    var changed = false;
    for (final node in _group) {
      if (isNodeLocked?.call(node) ?? false) continue;
      final current = node.scale;
      final components = <double>[current.x, current.y, current.z];
      components[axis] = (components[axis] * factor).clamp(minScale, maxScale);
      node.scale = vm.Vector3(components[0], components[1], components[2]);
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Multiplies all scale axes by [factor]. The factor is limited so no axis
  /// leaves [minScale]..[maxScale], keeping the scale positive and uniform
  /// when it started uniform.
  void scaleUniform(double factor) {
    var changed = false;
    for (final node in _group) {
      if (isNodeLocked?.call(node) ?? false) continue;
      final current = node.scale;
      final components = <double>[current.x, current.y, current.z];
      var factorMin = 0.0;
      var factorMax = double.infinity;
      for (final c in components) {
        if (c > 0) {
          factorMin = math.max(factorMin, minScale / c);
          factorMax = math.min(factorMax, maxScale / c);
        }
      }
      if (factorMin > factorMax) factorMin = factorMax;
      final applied = factor.clamp(factorMin, factorMax).toDouble();
      node.scale = vm.Vector3(
        components[0] * applied,
        components[1] * applied,
        components[2] * applied,
      );
      changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Restores identity position, rotation and scale on every grouped node.
  void reset() {
    for (final node in _group) {
      node.position = vm.Vector3.zero();
      node.rotation = vm.Quaternion.identity();
      node.scale = vm.Vector3(1, 1, 1);
    }
    notifyListeners();
  }
}

/// Converts a world-space translation into [node]'s parent space.
///
/// A node with no parent stores its position in world space, so the delta is
/// copied through. A parent rotation is inverted so the child moves the same
/// way in the world as an unparented node would.
vm.Vector3 parentLocalDelta(Node node, vm.Vector3 worldDelta) {
  final parent = node.parent;
  if (parent == null) return worldDelta.clone();
  final inverse = vm.Matrix3.copy(parent.globalTransform.getRotation())
    ..invert();
  return inverse.transformed(worldDelta.clone());
}

/// Converts a quaternion to XYZ Euler angles in degrees (intrinsic rotation
/// order X then Y then Z, matching `Rz * Ry * Rx`).
vm.Vector3 eulerDegreesFromQuaternion(vm.Quaternion q) {
  final n = q.normalized();
  final x = n.x, y = n.y, z = n.z, w = n.w;
  final m00 = 1 - 2 * (y * y + z * z);
  final m10 = 2 * (x * y + z * w);
  final m11 = 1 - 2 * (x * x + z * z);
  final m12 = 2 * (y * z - x * w);
  final m20 = 2 * (x * z - y * w);
  final m21 = 2 * (y * z + x * w);
  final m22 = 1 - 2 * (x * x + y * y);

  final ey = math.asin((-m20).clamp(-1.0, 1.0).toDouble());
  final double ex;
  final double ez;
  if (m20.abs() < 0.9999999) {
    ex = math.atan2(m21, m22);
    ez = math.atan2(m10, m00);
  } else {
    ex = math.atan2(-m12, m11);
    ez = 0;
  }
  return vm.Vector3(ex, ey, ez) * vm.radians2Degrees;
}
