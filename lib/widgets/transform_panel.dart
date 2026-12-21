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
  const TransformPanel({
    super.key,
    required this.controller,
    this.nodeModel,
    this.embedded = false,
  });

  final TransformEditorController? controller;
  final NodeManagingModel? nodeModel;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final model = nodeModel;
    if (c == null && model == null) {
      const contents = Column(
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
      );
      return embedded ? contents : const _PanelCard(child: contents);
    }
    final tabs = DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            labelStyle: TextStyle(fontSize: 11),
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
    );
    if (embedded) return tabs;
    return _PanelCard(child: SizedBox(height: 340, child: tabs));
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
        const SizedBox(height: 4),
        SizedBox(
          height: 32,
          child: FilledButton.tonalIcon(
            key: const ValueKey('components-add'),
            onPressed: nodeModel == null
                ? null
                : () => _openComponentPicker(context, nodeModel),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add Component', style: TextStyle(fontSize: 11)),
          ),
        ),
        const Divider(height: 10),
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

class _ComponentCard extends StatefulWidget {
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
  State<_ComponentCard> createState() => _ComponentCardState();
}

class _ComponentCardState extends State<_ComponentCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final component = widget.component;
    final model = widget.model;
    final index = widget.index;
    final title = switch (component) {
      CharacterControllerComponent() => 'Character Controller',
      RigidBodyComponent() => 'Rigid Body',
      _ => component.runtimeType.toString(),
    };
    final settings = switch (component) {
      CharacterControllerComponent() => _CharacterControllerSettings(
        model: model,
        controller: component,
      ),
      RigidBodyComponent() => _RigidBodySettings(
        model: model,
        controller: component,
      ),
      _ => null,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest
              .withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 34,
              child: Row(
                children: [
                  IconButton(
                    key: ValueKey('component-expand-$index'),
                    tooltip: _expanded
                        ? 'Collapse component settings'
                        : 'Expand component settings',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 26,
                      height: 30,
                    ),
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(
                      _expanded ? Icons.expand_more : Icons.chevron_right,
                      size: 18,
                    ),
                  ),
                  Checkbox(
                    key: ValueKey('component-enabled-$index'),
                    value: component.enabled,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (enabled) {
                      if (enabled != null) {
                        model.setComponentEnabled(component, enabled);
                      }
                    },
                  ),
                  const Icon(Icons.extension_outlined, size: 15),
                  const SizedBox(width: 6),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _expanded = !_expanded),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('component-delete-$index'),
                    tooltip: 'Remove component',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 30,
                    ),
                    onPressed: () => model.removeComponent(component),
                    icon: const Icon(Icons.delete_outline, size: 16),
                  ),
                  const SizedBox(width: 2),
                ],
              ),
            ),
            if (_expanded && settings != null) ...[
              Divider(
                height: 1,
                color: Theme.of(context).dividerColor.withValues(alpha: 0.45),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                child: settings,
              ),
            ],
          ],
        ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _InspectorGroupLabel('RIGID BODY'),
        Row(
          children: [
            const SizedBox(
              width: 76,
              child: Text('Body type', style: TextStyle(fontSize: 11)),
            ),
            Expanded(
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: Theme.of(context).dividerColor
                        .withValues(alpha: 0.55),
                  ),
                ),
                child: DropdownButton<physics.BodyType>(
                  key: const ValueKey('rigid-body-type'),
                  value: controller.bodyType,
                  isExpanded: true,
                  underline: const SizedBox.shrink(),
                  iconSize: 16,
                  style: const TextStyle(fontSize: 11),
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
              ),
            ),
          ],
        ),
        _CompactCheckSetting(
          keyName: 'rigid-body-use-gravity',
          label: 'Use gravity',
          value: controller.useGravity,
          onChanged: (enabled) => model.updateComponent(
            controller,
            () => controller.useGravity = enabled,
          ),
        ),
        const SizedBox(height: 4),
        const _InspectorGroupLabel('COLLIDER'),
        Row(
          children: [
            const SizedBox(
              width: 76,
              child: Text('Shape', style: TextStyle(fontSize: 11)),
            ),
            Expanded(
              child: Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: Theme.of(context).dividerColor
                        .withValues(alpha: 0.55),
                  ),
                ),
                child: DropdownButton<RigidBodyColliderShape>(
                  key: const ValueKey('rigid-body-collider-shape'),
                  value: controller.colliderShape,
                  isExpanded: true,
                  underline: const SizedBox.shrink(),
                  iconSize: 16,
                  style: const TextStyle(fontSize: 11),
                  items: [
                    const DropdownMenuItem(
                      value: RigidBodyColliderShape.box,
                      child: Text('Box'),
                    ),
                    const DropdownMenuItem(
                      value: RigidBodyColliderShape.sphere,
                      child: Text('Sphere'),
                    ),
                    const DropdownMenuItem(
                      value: RigidBodyColliderShape.capsule,
                      child: Text('Capsule'),
                    ),
                    DropdownMenuItem(
                      value: RigidBodyColliderShape.customMesh,
                      enabled: controller.node.meshNodes.isNotEmpty,
                      child: Text('Custom mesh'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    model.updateComponent(
                      controller,
                      () => controller.colliderShape = value,
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (controller.colliderShape == RigidBodyColliderShape.box) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 3),
            child: Text(
              'Half extents',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ),
          Row(
            children: [
              for (final (axis, label) in [(0, 'X'), (1, 'Y'), (2, 'Z')]) ...[
                if (axis > 0) const SizedBox(width: 4),
                Expanded(
                  child: _InspectorNumberField(
                    keyName: 'rigid-body-half-extent-$axis',
                    axis: label,
                    value: controller.halfExtents[axis],
                    min: 0.05,
                    max: 10,
                    onChanged: (value) => model.updateComponent(controller, () {
                      final extents = controller.halfExtents;
                      extents[axis] = value;
                      controller.halfExtents = extents;
                    }),
                  ),
                ),
              ],
            ],
          ),
        ] else if (controller.colliderShape ==
            RigidBodyColliderShape.customMesh) ...[
          const Padding(
            padding: EdgeInsets.only(bottom: 3),
            child: Text(
              'Mesh scale',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ),
          Row(
            children: [
              for (final (axis, label) in [(0, 'X'), (1, 'Y'), (2, 'Z')]) ...[
                if (axis > 0) const SizedBox(width: 4),
                Expanded(
                  child: _InspectorNumberField(
                    keyName: 'rigid-body-mesh-scale-$axis',
                    axis: label,
                    value: controller.meshScale[axis],
                    min: 0.05,
                    max: 10,
                    onChanged: (value) => model.updateComponent(controller, () {
                      final scale = controller.meshScale;
                      scale[axis] = value;
                      controller.meshScale = scale;
                    }),
                  ),
                ),
              ],
            ],
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              controller.colliderShape == RigidBodyColliderShape.sphere
                  ? 'Radius'
                  : 'Radius and half height',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _InspectorNumberField(
                  keyName: 'rigid-body-radius',
                  axis: 'R',
                  value: controller.radius,
                  min: 0.05,
                  max: 10,
                  onChanged: (value) => model.updateComponent(
                    controller,
                    () => controller.radius = value,
                  ),
                ),
              ),
              if (controller.colliderShape ==
                  RigidBodyColliderShape.capsule) ...[
                const SizedBox(width: 4),
                Expanded(
                  child: _InspectorNumberField(
                    keyName: 'rigid-body-half-height',
                    axis: 'H',
                    value: controller.halfHeight,
                    min: 0.05,
                    max: 10,
                    onChanged: (value) => model.updateComponent(
                      controller,
                      () => controller.halfHeight = value,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
        const Padding(
          padding: EdgeInsets.only(top: 5, bottom: 3),
          child: Text(
            'Position offset (local)',
            style: TextStyle(fontSize: 11, color: Colors.white70),
          ),
        ),
        Row(
          children: [
            for (final (axis, label) in [(0, 'X'), (1, 'Y'), (2, 'Z')]) ...[
              if (axis > 0) const SizedBox(width: 4),
              Expanded(
                child: _InspectorNumberField(
                  keyName: 'rigid-body-center-$axis',
                  axis: label,
                  value: controller.colliderCenter[axis],
                  min: -10,
                  max: 10,
                  signed: true,
                  onChanged: (value) => model.updateComponent(controller, () {
                    final center = controller.colliderCenter;
                    center[axis] = value;
                    controller.colliderCenter = center;
                  }),
                ),
              ),
            ],
          ],
        ),
        _CompactCheckSetting(
          keyName: 'rigid-body-preview-collider',
          label: 'Preview collider',
          value: controller.previewCollider,
          onChanged: (enabled) => model.updateComponent(
            controller,
            () => controller.previewCollider = enabled,
          ),
        ),
        Text(
          controller.colliderShape == RigidBodyColliderShape.customMesh
              ? 'Dynamic mesh colliders use a convex hull.'
              : 'Collider size starts from node bounds.',
          style: TextStyle(color: Colors.white54, fontSize: 10),
        ),
      ],
    );
  }
}

class _InspectorGroupLabel extends StatelessWidget {
  const _InspectorGroupLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 3),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.9),
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Divider(
              height: 1,
              color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactCheckSetting extends StatelessWidget {
  const _CompactCheckSetting({
    required this.keyName,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String keyName;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 11))),
          Checkbox(
            key: ValueKey(keyName),
            value: value,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onChanged: (checked) {
              if (checked != null) onChanged(checked);
            },
          ),
        ],
      ),
    );
  }
}

class _InspectorNumberField extends StatelessWidget {
  const _InspectorNumberField({
    required this.keyName,
    required this.axis,
    required this.value,
    required this.min,
    required this.max,
    this.signed = false,
    required this.onChanged,
  });

  final String keyName;
  final String axis;
  final double value;
  final double min;
  final double max;
  final bool signed;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: ValueKey(keyName),
      initialValue: value.toStringAsFixed(2),
      textAlign: TextAlign.center,
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: signed,
      ),
      textInputAction: TextInputAction.done,
      style: const TextStyle(fontSize: 10),
      decoration: InputDecoration(
        prefixText: '$axis ',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4)),
      ),
      onFieldSubmitted: (text) {
        final parsed = double.tryParse(text);
        if (parsed == null || !parsed.isFinite) return;
        onChanged(parsed.clamp(min, max).toDouble());
      },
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
          _CompactCheckSetting(
            keyName: 'character-enable-jump',
            label: 'Enable jump (Space)',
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
          _CompactCheckSetting(
            keyName: 'character-enable-running',
            label: 'Enable running (Shift)',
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
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: Theme.of(context).sliderTheme.copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
              ),
              child: Slider(
                key: ValueKey(keyName),
                value: safeValue,
                min: min,
                max: max,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 30,
            child: Text(
              safeValue.toStringAsFixed(1),
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 10),
            ),
          ),
        ],
      ),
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
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10),
            ),
          ),
          Expanded(
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.55),
                ),
              ),
              child: DropdownButton<String?>(
                key: ValueKey(keyName),
                value: validValue,
                isExpanded: true,
                underline: const SizedBox.shrink(),
                iconSize: 16,
                style: const TextStyle(fontSize: 10),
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
              ),
            ),
          ),
        ],
      ),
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
      titlePadding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      contentPadding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('component-search'),
              controller: _search,
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search, size: 18),
                hintText: 'Search components',
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 200,
              child: options.isEmpty
                  ? const Center(child: Text('No components found'))
                  : ListView(
                      padding: EdgeInsets.zero,
                      children: [
                        for (final option in options)
                          ListTile(
                            key: ValueKey('component-option-${option.name}'),
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            minLeadingWidth: 24,
                            leading: const Icon(
                              Icons.extension_outlined,
                              size: 16,
                            ),
                            title: Text(
                              option.name,
                              style: const TextStyle(fontSize: 12),
                            ),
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
        padding: const EdgeInsets.all(8),
        child: SizedBox(width: 260, child: child),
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
