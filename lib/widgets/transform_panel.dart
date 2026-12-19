import 'package:material_ui/material_ui.dart';
import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_scene/scene.dart' show Component, Node;
import 'package:vector_math/vector_math.dart' as vm;

import '../components/character_controller_component.dart';
import '../components/rigid_body_component.dart';
import '../controllers/transform_editor_controller.dart';
import '../gizmo/gizmo.dart';
import '../model_file_loader.dart';
import '../models/node_managing_model.dart';

/// Compact right-side inspector for transforms and node components.
class TransformPanel extends StatelessWidget {
  const TransformPanel({super.key, required this.controller, this.nodeModel});

  final TransformEditorController? controller;
  final NodeManagingModel? nodeModel;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final model = nodeModel;
    if (c == null && model == null) {
      return const _PanelCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Transform', style: TextStyle(fontWeight: FontWeight.w600)),
            SizedBox(height: 8),
            Text(
              'No model',
              key: ValueKey('transform-disabled'),
              style: TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ),
      );
    }
    return _PanelCard(
      child: DefaultTabController(
        length: 2,
        child: SizedBox(
          height: 340,
          child: Column(
            children: [
              const TabBar(
                labelStyle: TextStyle(fontSize: 12),
                tabs: [
                  Tab(text: 'Transform'),
                  Tab(text: 'Components'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    if (c == null)
                      const Center(
                        child: Text(
                          'No transform available',
                          key: ValueKey('transform-disabled'),
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      )
                    else
                      ListenableBuilder(
                        listenable: c,
                        builder: (context, _) => _TransformContents(c),
                      ),
                    _ComponentsContents(model: model),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TransformContents extends StatelessWidget {
  const _TransformContents(this.controller);

  final TransformEditorController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ModeButton(
                key: const ValueKey('transform-mode-move'),
                label: 'Move',
                shortcut: 'W',
                selected: c.mode == GizmoMode.move,
                onPressed: () => c.mode = GizmoMode.move,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _ModeButton(
                key: const ValueKey('transform-mode-rotate'),
                label: 'Rotate',
                shortcut: 'E',
                selected: c.mode == GizmoMode.rotate,
                onPressed: () => c.mode = GizmoMode.rotate,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: _ModeButton(
                key: const ValueKey('transform-mode-scale'),
                label: 'Scale',
                shortcut: 'R',
                selected: c.mode == GizmoMode.scale,
                onPressed: () => c.mode = GizmoMode.scale,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _VectorReadout(
          label: 'Position',
          prefix: 'transform-pos',
          values: c.position,
          digits: 2,
        ),
        const SizedBox(height: 6),
        _VectorReadout(
          label: 'Rotation (°)',
          prefix: 'transform-rot',
          values: c.rotationDegrees,
          digits: 1,
        ),
        const SizedBox(height: 6),
        _VectorReadout(
          label: 'Scale',
          prefix: 'transform-scale',
          values: c.scale,
          digits: 2,
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          key: const ValueKey('transform-reset'),
          onPressed: c.reset,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 6),
            minimumSize: const Size(0, 32),
          ),
          child: const Text('Reset'),
        ),
      ],
    );
  }
}

class _ComponentsContents extends StatelessWidget {
  const _ComponentsContents({required this.model});

  final NodeManagingModel? model;

  @override
  Widget build(BuildContext context) {
    final nodeModel = model;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const ValueKey('components-add'),
          onPressed: nodeModel == null
              ? null
              : () => _openComponentPicker(context, nodeModel),
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add Component'),
        ),
        const Divider(height: 16),
        if (nodeModel == null)
          const Expanded(
            child: Center(
              child: Text(
                'Select an object',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ),
          )
        else
          Expanded(
            child: ListenableBuilder(
              listenable: nodeModel,
              builder: (context, _) {
                final components = nodeModel.components;
                if (components.isEmpty) {
                  return const Center(
                    child: Text(
                      'No components',
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    for (var index = 0; index < components.length; index++)
                      _ComponentCard(
                        key: ValueKey('node-component-$index'),
                        model: nodeModel,
                        component: components[index],
                        index: index,
                      ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

class _ComponentCard extends StatelessWidget {
  const _ComponentCard({
    super.key,
    required this.model,
    required this.component,
    required this.index,
  });

  final NodeManagingModel model;
  final Component component;
  final int index;

  @override
  Widget build(BuildContext context) {
    final controller = component;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Column(
        children: [
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.only(left: 8, right: 2),
            leading: const Icon(Icons.extension, size: 16),
            title: Text(switch (component) {
              CharacterControllerComponent() => 'Character Controller',
              RigidBodyComponent() => 'Rigid Body',
              _ => component.runtimeType.toString(),
            }, style: const TextStyle(fontSize: 12)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  key: ValueKey('component-enabled-$index'),
                  value: component.enabled,
                  onChanged: (enabled) =>
                      model.setComponentEnabled(component, enabled),
                ),
                IconButton(
                  key: ValueKey('component-delete-$index'),
                  tooltip: 'Remove component',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => model.removeComponent(component),
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
          ),
          if (controller is CharacterControllerComponent)
            _CharacterControllerSettings(model: model, controller: controller),
          if (controller is RigidBodyComponent)
            _RigidBodySettings(model: model, controller: controller),
        ],
      ),
    );
  }
}

class _RigidBodySettings extends StatelessWidget {
  const _RigidBodySettings({required this.model, required this.controller});

  final NodeManagingModel model;
  final RigidBodyComponent controller;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<physics.BodyType>(
            key: const ValueKey('rigid-body-type'),
            initialValue: controller.bodyType,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Body type',
              isDense: true,
            ),
            items: const [
              DropdownMenuItem(
                value: physics.BodyType.dynamic_,
                child: Text('Dynamic'),
              ),
              DropdownMenuItem(
                value: physics.BodyType.fixed,
                child: Text('Fixed'),
              ),
              DropdownMenuItem(
                value: physics.BodyType.kinematic,
                child: Text('Kinematic'),
              ),
            ],
            onChanged: (value) {
              if (value == null) return;
              model.updateComponent(
                controller,
                () => controller.bodyType = value,
              );
            },
          ),
          SwitchListTile(
            key: const ValueKey('rigid-body-use-gravity'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Use gravity'),
            value: controller.useGravity,
            onChanged: (enabled) => model.updateComponent(
              controller,
              () => controller.useGravity = enabled,
            ),
          ),
          for (final (axis, label) in [
            (0, 'Collider half-width (X)'),
            (1, 'Collider half-height (Y)'),
            (2, 'Collider half-depth (Z)'),
          ])
            _NumericSetting(
              label: label,
              value: controller.halfExtents[axis],
              min: 0.05,
              max: 10,
              onChanged: (value) => model.updateComponent(controller, () {
                final extents = controller.halfExtents;
                extents[axis] = value;
                controller.halfExtents = extents;
              }),
              keyName: 'rigid-body-half-extent-$axis',
            ),
          Text(
            'Box collider auto-sized to the node bounds.',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _CharacterControllerSettings extends StatelessWidget {
  const _CharacterControllerSettings({
    required this.model,
    required this.controller,
  });

  final NodeManagingModel model;
  final CharacterControllerComponent controller;

  @override
  Widget build(BuildContext context) {
    final animations = controller.animationOptions;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _NumericSetting(
            label: 'Walk speed',
            value: controller.walkSpeed,
            min: 0.1,
            max: 12,
            onChanged: (value) => model.updateComponent(
              controller,
              () => controller.walkSpeed = value,
            ),
            keyName: 'character-walk-speed',
          ),
          SwitchListTile(
            key: const ValueKey('character-enable-jump'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable jump (Space)'),
            value: controller.enableJump,
            onChanged: (enabled) => model.updateComponent(
              controller,
              () => controller.enableJump = enabled,
            ),
          ),
          if (controller.enableJump)
            _AnimationSetting(
              label: 'Jump animation',
              value: controller.jumpAnimation,
              animations: animations,
              onChanged: (value) => model.updateComponent(
                controller,
                () => controller.jumpAnimation = value,
              ),
              keyName: 'character-jump-animation',
            ),
          if (controller.enableJump)
            _NumericSetting(
              label: 'Jump velocity',
              value: controller.jumpVelocity,
              min: 0,
              max: 15,
              onChanged: (value) => model.updateComponent(
                controller,
                () => controller.jumpVelocity = value,
              ),
              keyName: 'character-jump-velocity',
            ),
          SwitchListTile(
            key: const ValueKey('character-enable-running'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Enable running (Shift)'),
            value: controller.enableRunning,
            onChanged: (enabled) => model.updateComponent(
              controller,
              () => controller.enableRunning = enabled,
            ),
          ),
          if (controller.enableRunning)
            _NumericSetting(
              label: 'Run speed',
              value: controller.runSpeed,
              min: 0.1,
              max: 20,
              onChanged: (value) => model.updateComponent(
                controller,
                () => controller.runSpeed = value,
              ),
              keyName: 'character-run-speed',
            ),
          if (controller.enableRunning)
            _AnimationSetting(
              label: 'Run animation',
              value: controller.runAnimation,
              animations: animations,
              onChanged: (value) => model.updateComponent(
                controller,
                () => controller.runAnimation = value,
              ),
              keyName: 'character-run-animation',
            ),
          _AnimationSetting(
            label: 'Walk animation',
            value: controller.walkAnimation,
            animations: animations,
            onChanged: (value) => model.updateComponent(
              controller,
              () => controller.walkAnimation = value,
            ),
            keyName: 'character-walk-animation',
          ),
          _AnimationSetting(
            label: 'Idle animation',
            value: controller.idleAnimation,
            animations: animations,
            onChanged: (value) => model.updateComponent(
              controller,
              () => controller.idleAnimation = value,
            ),
            keyName: 'character-idle-animation',
          ),
          _NumericSetting(
            label: 'Animation speed',
            value: controller.animationPlaybackSpeed,
            min: 0.1,
            max: 3,
            onChanged: (value) => model.updateComponent(
              controller,
              () => controller.animationPlaybackSpeed = value,
            ),
            keyName: 'character-animation-speed',
          ),
          const Text(
            'Unassigned animations do not affect movement.',
            style: TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _NumericSetting extends StatelessWidget {
  const _NumericSetting({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.keyName,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final safeValue = value.clamp(min, max).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
            Text(safeValue.toStringAsFixed(1)),
          ],
        ),
        Slider(
          key: ValueKey(keyName),
          value: safeValue,
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _AnimationSetting extends StatelessWidget {
  const _AnimationSetting({
    required this.label,
    required this.value,
    required this.animations,
    required this.onChanged,
    required this.keyName,
  });

  final String label;
  final String? value;
  final List<ModelAnimationEntry> animations;
  final ValueChanged<String?> onChanged;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final validValue = animations.any((entry) => entry.label == value)
        ? value
        : null;
    return DropdownButtonFormField<String?>(
      key: ValueKey(keyName),
      initialValue: validValue,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Not selected'),
        ),
        for (final entry in animations)
          DropdownMenuItem<String?>(
            value: entry.label,
            child: Text(entry.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

Future<void> _openComponentPicker(
  BuildContext context,
  NodeManagingModel model,
) async {
  final definition = await showDialog<NodeComponentDefinition>(
    context: context,
    builder: (_) => _ComponentPickerDialog(node: model.node),
  );
  if (definition == null || !context.mounted) return;
  model.addComponent(definition.create(model.node));
}

class _ComponentPickerDialog extends StatefulWidget {
  const _ComponentPickerDialog({required this.node});

  final Node node;

  @override
  State<_ComponentPickerDialog> createState() => _ComponentPickerDialogState();
}

class _ComponentPickerDialogState extends State<_ComponentPickerDialog> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final options = availableNodeComponents
        .where(
          (option) =>
              option.canAddTo(widget.node) &&
              option.name.toLowerCase().contains(query),
        )
        .toList();
    return AlertDialog(
      title: const Text('Add Component'),
      content: SizedBox(
        width: 300,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('component-search'),
              controller: _search,
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search components',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 240,
              child: options.isEmpty
                  ? const Center(child: Text('No components found'))
                  : ListView(
                      children: [
                        for (final option in options)
                          ListTile(
                            key: ValueKey('component-option-${option.name}'),
                            leading: const Icon(Icons.extension),
                            title: Text(option.name),
                            onTap: () => Navigator.pop(context, option),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _PanelCard extends StatelessWidget {
  const _PanelCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: SizedBox(width: 232, child: child),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  const _ModeButton({
    super.key,
    required this.label,
    required this.shortcut,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final String shortcut;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final child = Text(
      label,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 11),
    );
    return Tooltip(
      message: '$label ($shortcut)',
      child: selected
          ? FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                minimumSize: const Size(0, 30),
                visualDensity: VisualDensity.compact,
              ),
              child: child,
            )
          : OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                minimumSize: const Size(0, 30),
                visualDensity: VisualDensity.compact,
              ),
              child: child,
            ),
    );
  }
}

class _VectorReadout extends StatelessWidget {
  const _VectorReadout({
    required this.label,
    required this.prefix,
    required this.values,
    required this.digits,
  });

  final String label;
  final String prefix;
  final vm.Vector3 values;
  final int digits;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(fontSize: 11);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Colors.white60),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            _cell('X', values.x, ValueKey('$prefix-x'), style),
            const SizedBox(width: 4),
            _cell('Y', values.y, ValueKey('$prefix-y'), style),
            const SizedBox(width: 4),
            _cell('Z', values.z, ValueKey('$prefix-z'), style),
          ],
        ),
      ],
    );
  }

  Widget _cell(String axis, double value, Key key, TextStyle style) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          value.toStringAsFixed(digits),
          key: key,
          style: style,
          textAlign: TextAlign.right,
        ),
      ),
    );
  }
}
