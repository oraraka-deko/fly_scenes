import 'package:flutter/foundation.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Selection, visibility, and lock state for the viewport outliner.
class SceneSelectionController extends ChangeNotifier {
  static final vm.Vector4 highlightColor = vm.Vector4(0.30, 0.55, 1.0, 1);

  final List<Node> _selected = [];
  final Set<Node> _locked = {};
  final Set<Node> _highlighted = {};

  /// Selection order. The last entry is the gizmo's active object.
  List<Node> get selected => List.unmodifiable(_selected);

  Node? get primary => _selected.isEmpty ? null : _selected.last;

  bool isSelected(Node node) => _selected.contains(node);

  bool isLocked(Node node) => _locked.contains(node);

  /// Replaces the selection, or toggles [node] when [additive] is set.
  ///
  /// Locked nodes are ignored.
  void select(Node node, {bool additive = false}) {
    if (_locked.contains(node)) return;
    if (additive) {
      if (!_selected.remove(node)) _selected.add(node);
    } else {
      _selected
        ..clear()
        ..add(node);
    }
    _syncHighlights();
    notifyListeners();
  }

  void clear() {
    if (_selected.isEmpty) return;
    _selected.clear();
    _syncHighlights();
    notifyListeners();
  }

  void setVisible(Node node, bool visible) {
    if (node.visible == visible) return;
    node.visible = visible;
    notifyListeners();
  }

  void setLocked(Node node, bool locked) {
    final changed = locked ? _locked.add(node) : _locked.remove(node);
    if (!changed && !(locked && _selected.contains(node))) return;
    if (locked) _selected.remove(node);
    _syncHighlights();
    notifyListeners();
  }

  /// Drops selection, locks, and highlights for [root] and its descendants.
  void discardSubtree(Node root) {
    bool drop(Node node) {
      final selected = _selected.remove(node);
      final locked = _locked.remove(node);
      if (_highlighted.remove(node)) node.highlightColor = null;
      return selected || locked;
    }

    var changed = drop(root);
    void walk(Node node) {
      for (final child in node.children) {
        changed = drop(child) || changed;
        walk(child);
      }
    }

    walk(root);
    if (changed) notifyListeners();
  }

  void _syncHighlights() {
    final keep = _selected.toSet();
    for (final node in _highlighted.toList()) {
      if (keep.contains(node)) continue;
      node.highlightColor = null;
      _highlighted.remove(node);
    }
    for (final node in _selected) {
      node.highlightColor = highlightColor;
      _highlighted.add(node);
    }
  }
}
