import 'package:flutter/foundation.dart';
import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_scene/scene.dart';

import '../components/character_controller_component.dart';
import '../components/rigid_body_component.dart';

class NodeManagingModel extends ChangeNotifier {
  NodeManagingModel(this.node)
    : _components = node.getComponents<Component>().toList();

  final Node node;
  final List<Component> _components;

  List<Component> get components => List.unmodifiable(_components);

  void addComponent(Component component) {
    node.addComponent(component);
    _components.add(component);
    notifyListeners();
  }

  void removeComponent(Component component) {
    _requireManaged(component);
    node.removeComponent(component);
    _components.remove(component);
    notifyListeners();
  }

  void setComponentEnabled(Component component, bool enabled) {
    _requireManaged(component);
    if (component.enabled == enabled) return;
    if (!enabled && component is CharacterControllerComponent) {
      component.stopAnimation();
    }
    if (component is RigidBodyComponent) {
      component.setInspectorEnabled(enabled);
    } else {
      component.enabled = enabled;
    }
    notifyListeners();
  }

  void updateComponent(Component component, VoidCallback update) {
    _requireManaged(component);
    update();
    notifyListeners();
  }

  void _requireManaged(Component component) {
    if (!_components.contains(component)) {
      throw StateError('Component is not managed by this node');
    }
  }
}

class NodeComponentDefinition {
  const NodeComponentDefinition({
    required this.name,
    required this.create,
    this.canAdd,
  });

  final String name;
  final Component Function(Node node) create;
  final bool Function(Node node)? canAdd;

  bool canAddTo(Node node) => canAdd?.call(node) ?? true;
}

final List<NodeComponentDefinition> availableNodeComponents = [
  NodeComponentDefinition(
    name: 'Character Controller',
    create: (node) {
      final floorY = node.combinedWorldBounds?.min.y;
      return CharacterControllerComponent(
        groundPlaneHeight: floorY ?? 0,
        footOffset: floorY == null
            ? 0
            : node.globalTransform.getTranslation().y - floorY,
      );
    },
    canAdd: (node) =>
        node.getComponents<CharacterControllerComponent>().isEmpty,
  ),
  NodeComponentDefinition(
    name: 'Rigid Body',
    create: RigidBodyComponent.forNode,
    canAdd: (node) =>
        node.getComponents<RigidBodyComponent>().isEmpty &&
        node.getComponents<physics.RigidBody>().isEmpty &&
        node.getComponents<physics.Collider>().isEmpty,
  ),
  NodeComponentDefinition(name: 'Camera', create: (_) => CameraComponent()),
];
