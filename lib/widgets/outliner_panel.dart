import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_scene/scene.dart' hide Material;

import '../controllers/scene_selection.dart';
import '../viewport/hierarchy.dart';
import '../viewport/scene_outline.dart';

/// Scene hierarchy: imported nodes plus the camera, grid, and ground.
class OutlinerPanel extends StatefulWidget {
  const OutlinerPanel({
    super.key,
    required this.selection,
    required this.roots,
    required this.groups,
    required this.models,
    required this.isProtected,
    this.lightVisible = true,
    this.onLightVisible,
    this.onAddGroup,
    this.onDelete,
    this.onRename,
    this.onDeleteNode,
    this.onReparent,
  });

  final SceneSelectionController selection;
  final List<Node> roots;
  final Set<Node> groups;
  final Set<Node> models;
  final bool Function(Node node) isProtected;
  final bool lightVisible;
  final ValueChanged<bool>? onLightVisible;
  final VoidCallback? onAddGroup;
  final VoidCallback? onDelete;
  final ValueChanged<Node>? onRename;
  final ValueChanged<Node>? onDeleteNode;
  final void Function(Node node, Node? parent)? onReparent;

  @override
  State<OutlinerPanel> createState() => _OutlinerPanelState();
}

class _OutlinerPanelState extends State<OutlinerPanel> {
  final Set<Node> _expanded = {};
  final Set<Node> _collapsed = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rows = buildOutlineRows(
      roots: widget.roots,
      expanded: _expanded,
      collapsed: _collapsed,
      groups: widget.groups,
      models: widget.models,
    );
    return Card(
      elevation: 6,
      child: SizedBox(
        width: 312,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Outliner', style: theme.textTheme.titleSmall),
                  ),
                  IconButton(
                    key: const ValueKey('outliner-add-group'),
                    tooltip: 'Add group',
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onAddGroup,
                    icon: const Icon(
                      Icons.create_new_folder_outlined,
                      size: 18,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('outliner-delete'),
                    tooltip: 'Delete selected',
                    visualDensity: VisualDensity.compact,
                    onPressed: widget.onDelete,
                    icon: const Icon(Icons.delete_outline, size: 18),
                  ),
                ],
              ),
            ),
            DragTarget<Node>(
              onWillAcceptWithDetails: (details) =>
                  widget.onReparent != null &&
                  !widget.isProtected(details.data) &&
                  !details.data.isJoint,
              onAcceptWithDetails: (details) {
                widget.onReparent?.call(details.data, null);
              },
              builder: (context, candidate, _) {
                final hot = candidate.isNotEmpty;
                return Container(
                  height: 22,
                  alignment: Alignment.centerLeft,
                  color: hot
                      ? theme.colorScheme.primary.withValues(alpha: 0.28)
                      : Colors.transparent,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Drop here for world',
                    style: theme.textTheme.labelSmall,
                  ),
                );
              },
            ),
            const Divider(height: 1),
            Expanded(
              child: ListenableBuilder(
                listenable: widget.selection,
                builder: (context, _) {
                  return ListView(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    children: [
                      if (widget.onLightVisible != null)
                        _LightRow(
                          visible: widget.lightVisible,
                          onVisible: widget.onLightVisible!,
                        ),
                      for (final row in rows)
                        _NodeRow(
                          row: row,
                          selected: widget.selection.isSelected(row.node),
                          locked: widget.selection.isLocked(row.node),
                          protected: widget.isProtected(row.node),
                          joint: row.node.isJoint,
                          onExpand: () => _toggleExpanded(row),
                          onSelect: (extend) => widget.selection.select(
                            row.node,
                            additive: extend,
                          ),
                          onVisible: (visible) =>
                              widget.selection.setVisible(row.node, visible),
                          onLocked: (locked) =>
                              widget.selection.setLocked(row.node, locked),
                          onRename: widget.onRename == null
                              ? null
                              : () => widget.onRename!(row.node),
                          onDelete: widget.onDeleteNode == null
                              ? null
                              : () => widget.onDeleteNode!(row.node),
                          onAddGroup: widget.onAddGroup == null
                              ? null
                              : () {
                                  widget.selection.select(row.node);
                                  widget.onAddGroup!();
                                },
                          onReparent: widget.onReparent,
                          canAccept: (dragged) => _canAccept(dragged, row.node),
                          onDrop: (dragged) {
                            _expanded.add(row.node);
                            _collapsed.remove(row.node);
                            widget.onReparent?.call(dragged, row.node);
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _canAccept(Node dragged, Node target) {
    if (widget.onReparent == null) return false;
    if (widget.isProtected(dragged) ||
        widget.isProtected(target) ||
        dragged.isJoint ||
        target.isJoint) {
      return false;
    }
    if (identical(dragged, target) || isInSubtree(target, dragged)) {
      return false;
    }
    return true;
  }

  void _toggleExpanded(OutlineRow row) {
    setState(() {
      if (row.expanded) {
        _expanded.remove(row.node);
        _collapsed.add(row.node);
      } else {
        _collapsed.remove(row.node);
        _expanded.add(row.node);
      }
    });
  }
}

class _LightRow extends StatelessWidget {
  const _LightRow({required this.visible, required this.onVisible});

  final bool visible;
  final ValueChanged<bool> onVisible;

  @override
  Widget build(BuildContext context) {
    return _RowShell(
      depth: 0,
      selected: false,
      icon: Icons.light_mode,
      label: 'Directional light',
      visible: visible,
      locked: false,
      onSelect: (_) {},
      onVisible: onVisible,
      onLocked: null,
    );
  }
}

class _NodeRow extends StatelessWidget {
  const _NodeRow({
    required this.row,
    required this.selected,
    required this.locked,
    required this.protected,
    required this.joint,
    required this.onExpand,
    required this.onSelect,
    required this.onVisible,
    required this.onLocked,
    required this.canAccept,
    required this.onDrop,
    this.onRename,
    this.onDelete,
    this.onAddGroup,
    this.onReparent,
  });

  final OutlineRow row;
  final bool selected;
  final bool locked;
  final bool protected;
  final bool joint;
  final VoidCallback onExpand;
  final void Function(bool extend) onSelect;
  final ValueChanged<bool> onVisible;
  final ValueChanged<bool> onLocked;
  final bool Function(Node dragged) canAccept;
  final ValueChanged<Node> onDrop;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  final VoidCallback? onAddGroup;
  final void Function(Node node, Node? parent)? onReparent;

  @override
  Widget build(BuildContext context) {
    final shell = _RowShell(
      depth: row.depth,
      selected: selected,
      icon: _icon(row.kind),
      label: row.label,
      visible: row.node.visible,
      locked: locked,
      expandable: row.expandable,
      expanded: row.expanded,
      onExpand: onExpand,
      onSelect: onSelect,
      onVisible: onVisible,
      onLocked: onLocked,
      onRename: protected ? null : onRename,
      onDelete: protected || joint ? null : onDelete,
      onAddInside: protected || joint ? null : onAddGroup,
    );
    if (protected || joint || onReparent == null) return shell;
    return DragTarget<Node>(
      onWillAcceptWithDetails: (details) => canAccept(details.data),
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, candidate, _) {
        final hot = candidate.isNotEmpty;
        final body = hot
            ? ColoredBox(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.35),
                child: shell,
              )
            : shell;
        return Draggable<Node>(
          data: row.node,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: _DragChip(label: row.label),
          childWhenDragging: Opacity(opacity: 0.35, child: body),
          child: body,
        );
      },
    );
  }
}

class _DragChip extends StatelessWidget {
  const _DragChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 4,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(label),
      ),
    );
  }
}

class _RowShell extends StatelessWidget {
  const _RowShell({
    required this.depth,
    required this.selected,
    required this.icon,
    required this.label,
    required this.visible,
    required this.locked,
    required this.onSelect,
    required this.onVisible,
    this.onLocked,
    this.onRename,
    this.onDelete,
    this.onAddInside,
    this.expandable = false,
    this.expanded = false,
    this.onExpand,
  });

  final int depth;
  final bool selected;
  final IconData icon;
  final String label;
  final bool visible;
  final bool locked;
  final bool expandable;
  final bool expanded;
  final VoidCallback? onExpand;
  final void Function(bool extend) onSelect;
  final ValueChanged<bool> onVisible;
  final ValueChanged<bool>? onLocked;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  final VoidCallback? onAddInside;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: selected
          ? theme.colorScheme.primary.withValues(alpha: 0.22)
          : Colors.transparent,
      child: InkWell(
        onTap: () => onSelect(
          HardwareKeyboard.instance.isShiftPressed ||
              HardwareKeyboard.instance.isControlPressed ||
              HardwareKeyboard.instance.isMetaPressed,
        ),
        child: Padding(
          padding: EdgeInsets.only(left: 4.0 + depth * 12),
          child: SizedBox(
            height: 32,
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  child: expandable
                      ? IconButton(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          onPressed: onExpand,
                          icon: Icon(
                            expanded ? Icons.expand_more : Icons.chevron_right,
                            size: 16,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Icon(icon, size: 14),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: visible ? null : theme.disabledColor,
                    ),
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  tooltip: visible ? 'Hide' : 'Show',
                  onPressed: () => onVisible(!visible),
                  icon: Icon(
                    visible ? Icons.visibility : Icons.visibility_off,
                    size: 14,
                  ),
                ),
                if (onLocked != null)
                  IconButton(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    tooltip: locked ? 'Unlock' : 'Lock',
                    onPressed: () => onLocked!(!locked),
                    icon: Icon(locked ? Icons.lock : Icons.lock_open, size: 14),
                  ),
                if (onRename != null || onDelete != null || onAddInside != null)
                  SizedBox(
                    width: 24,
                    height: 32,
                    child: PopupMenuButton<String>(
                      tooltip: 'Object menu',
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      splashRadius: 14,
                      onSelected: (value) {
                        switch (value) {
                          case 'rename':
                            onRename?.call();
                          case 'group':
                            onAddInside?.call();
                          case 'delete':
                            onDelete?.call();
                        }
                      },
                      itemBuilder: (context) => [
                        if (onRename != null)
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                        if (onAddInside != null)
                          const PopupMenuItem(
                            value: 'group',
                            child: Text('Add group inside'),
                          ),
                        if (onDelete != null)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

IconData _icon(OutlineKind kind) {
  return switch (kind) {
    OutlineKind.model => Icons.view_in_ar,
    OutlineKind.group => Icons.folder_outlined,
    OutlineKind.mesh => Icons.category_outlined,
    OutlineKind.armature => Icons.accessibility_new,
    OutlineKind.bone => Icons.commit,
    OutlineKind.camera => Icons.videocam_outlined,
    OutlineKind.light => Icons.light_mode,
    OutlineKind.helper => Icons.grid_on,
    OutlineKind.empty => Icons.crop_square,
  };
}
