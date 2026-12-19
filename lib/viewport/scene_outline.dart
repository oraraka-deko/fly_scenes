import 'package:flutter_scene/scene.dart';

/// What an outliner row represents.
enum OutlineKind {
  model,
  group,
  mesh,
  armature,
  bone,
  camera,
  light,
  helper,
  empty,
}

/// One visible row of the scene outliner.
class OutlineRow {
  const OutlineRow({
    required this.node,
    required this.label,
    required this.depth,
    required this.kind,
    required this.expandable,
    required this.expanded,
  });

  final Node node;
  final String label;
  final int depth;
  final OutlineKind kind;
  final bool expandable;
  final bool expanded;
}

/// Classifies [node] for the outliner icon.
OutlineKind outlineKindFor(
  Node node, {
  Set<Node> groups = const {},
  Set<Node> models = const {},
}) {
  if (groups.contains(node)) return OutlineKind.group;
  if (models.contains(node)) return OutlineKind.model;
  if (node.getComponents<CameraComponent>().isNotEmpty) {
    return OutlineKind.camera;
  }
  if (node.getComponents<DirectionalLightComponent>().isNotEmpty) {
    return OutlineKind.light;
  }
  if (node.isJoint) return OutlineKind.bone;
  if (node.mesh != null) return OutlineKind.mesh;
  final name = node.name.toLowerCase();
  if (name.contains('armature') ||
      node.children.any((child) => child.isJoint)) {
    return OutlineKind.armature;
  }
  if (name == 'grid' || name == 'ground') return OutlineKind.helper;
  return OutlineKind.empty;
}

/// Flattens [roots] into visible rows.
///
/// A node is expanded when it is in [expanded], collapsed when it is in
/// [collapsed], and otherwise open unless it is a bone. Bones start folded
/// so a skeleton does not fill the list.
List<OutlineRow> buildOutlineRows({
  required List<Node> roots,
  required Set<Node> expanded,
  required Set<Node> collapsed,
  Set<Node> groups = const {},
  Set<Node> models = const {},
}) {
  final rows = <OutlineRow>[];
  void walk(Node node, int depth) {
    final children = node.children;
    final expandable = children.isNotEmpty;
    final open = expanded.contains(node)
        ? true
        : collapsed.contains(node)
        ? false
        : !node.isJoint;
    rows.add(
      OutlineRow(
        node: node,
        label: _label(node),
        depth: depth,
        kind: outlineKindFor(node, groups: groups, models: models),
        expandable: expandable,
        expanded: open,
      ),
    );
    if (!open) return;
    for (final child in children) {
      walk(child, depth + 1);
    }
  }

  for (final root in roots) {
    walk(root, 0);
  }
  return rows;
}

String _label(Node node) {
  final name = node.name.trim();
  if (name.isNotEmpty) return name;
  return switch (outlineKindFor(node)) {
    OutlineKind.model => 'Model',
    OutlineKind.group => 'Group',
    OutlineKind.camera => 'Camera',
    OutlineKind.light => 'Light',
    OutlineKind.mesh => 'Mesh',
    OutlineKind.armature => 'Armature',
    OutlineKind.bone => 'Bone',
    OutlineKind.helper => 'Helper',
    OutlineKind.empty => 'Object',
  };
}
