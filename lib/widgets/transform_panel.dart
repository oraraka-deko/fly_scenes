import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../controllers/transform_editor_controller.dart';
import '../gizmo/gizmo.dart';

/// Compact right-side panel with the transform tool selector, live XYZ
/// readouts and a reset button. Disabled (controller null) while the model is
/// loading or failed to load.
class TransformPanel extends StatelessWidget {
  const TransformPanel({super.key, required this.controller});

  final TransformEditorController? controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    if (c == null) {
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
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        return _PanelCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Transform',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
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
          ),
        );
      },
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
        child: SizedBox(width: 212, child: child),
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
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.white60)),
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
