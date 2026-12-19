import 'package:flutter_scene/scene.dart';

/// True when [node] is [ancestor] or sits under it.
bool isInSubtree(Node node, Node ancestor) {
  var current = node;
  while (true) {
    if (identical(current, ancestor)) return true;
    final parent = current.parent;
    if (parent == null) return false;
    current = parent;
  }
}

/// A display name that does not collide with [existing].
String uniqueNodeName(String desired, Iterable<String> existing) {
  final taken = existing.toSet();
  final base = desired.trim().isEmpty ? 'Object' : desired.trim();
  if (!taken.contains(base)) return base;
  var index = 2;
  while (taken.contains('$base $index')) {
    index++;
  }
  return '$base $index';
}

/// Moves [node] under [parent], or onto [worldRoot] when [parent] is null.
///
/// The world transform is kept, so the object stays where it is and then
/// follows the new parent. Protected nodes, a drop onto itself, and a drop
/// onto one of its own descendants are refused.
bool reparentNode({
  required Node node,
  required Node? parent,
  required Node worldRoot,
  required bool Function(Node node) isProtected,
}) {
  if (isProtected(node)) return false;
  if (identical(node, worldRoot)) return false;
  if (parent != null) {
    if (isProtected(parent)) return false;
    if (identical(parent, node) || isInSubtree(parent, node)) return false;
  }
  final destination = parent ?? worldRoot;
  if (identical(node.parent, destination)) return false;

  final world = node.globalTransform.clone();
  node.parent?.remove(node);
  destination.add(node);
  node.globalTransform = world;
  return true;
}
