import 'package:material_ui/material_ui.dart';

import '../controllers/transform_editor_controller.dart';
import '../controllers/viewport_camera_controller.dart';
import '../gizmo/gizmo.dart';

/// Top-right toolbar for the scene test, framing, view reset, and transform
/// tools (W/E/R).
class ViewToolbar extends StatelessWidget {
  const ViewToolbar({
    super.key,
    required this.controller,
    required this.editor,
    required this.onFrame,
    required this.isTestRunning,
    required this.isTestStarting,
    required this.canRunTest,
    required this.onToggleTest,
  });

  final ViewportCameraController controller;
  final TransformEditorController? editor;
  final VoidCallback onFrame;
  final bool isTestRunning;
  final bool isTestStarting;
  final bool canRunTest;
  final VoidCallback onToggleTest;

  @override
  Widget build(BuildContext context) {
    final currentEditor = editor;
    if (currentEditor == null) {
      return _buildBar(null);
    }
    return ListenableBuilder(
      listenable: currentEditor,
      builder: (context, _) => _buildBar(currentEditor),
    );
  }

  Widget _buildBar(TransformEditorController? editor) {
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _barButton(
              key: const ValueKey('view-frame'),
              label: 'Frame (F)',
              tooltip: 'Frame the model (F)',
              onPressed: onFrame,
            ),
            const SizedBox(width: 6),
            _barButton(
              key: const ValueKey('view-reset'),
              label: 'Reset View',
              tooltip: 'Reset the view to the initial framed pose',
              onPressed: controller.resetView,
            ),
            const SizedBox(width: 6),
            _barButton(
              key: const ValueKey('view-run-test'),
              label: isTestRunning
                  ? 'Stop Test'
                  : isTestStarting
                  ? 'Preparing...'
                  : 'Run Test',
              tooltip: isTestRunning
                  ? 'Stop the scene test'
                  : 'Run the physics and character controller test',
              onPressed: isTestStarting
                  ? null
                  : canRunTest || isTestRunning
                  ? onToggleTest
                  : null,
            ),
            const SizedBox(width: 10),
            _toolButton(
              key: const ValueKey('view-tool-move'),
              label: 'Move (W)',
              tooltip: 'Move tool (W)',
              selected: editor?.mode == GizmoMode.move,
              onPressed: editor == null
                  ? null
                  : () => editor.mode = GizmoMode.move,
            ),
            const SizedBox(width: 4),
            _toolButton(
              key: const ValueKey('view-tool-rotate'),
              label: 'Rotate (E)',
              tooltip: 'Rotate tool (E)',
              selected: editor?.mode == GizmoMode.rotate,
              onPressed: editor == null
                  ? null
                  : () => editor.mode = GizmoMode.rotate,
            ),
            const SizedBox(width: 4),
            _toolButton(
              key: const ValueKey('view-tool-scale'),
              label: 'Scale (R)',
              tooltip: 'Scale tool (R)',
              selected: editor?.mode == GizmoMode.scale,
              onPressed: editor == null
                  ? null
                  : () => editor.mode = GizmoMode.scale,
            ),
          ],
        ),
      ),
    );
  }

  Widget _barButton({
    required Key key,
    required String label,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    return Tooltip(
      message: tooltip,
      child: OutlinedButton(
        key: key,
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: const Size(0, 32),
          visualDensity: VisualDensity.compact,
        ),
        child: Text(label, style: const TextStyle(fontSize: 11)),
      ),
    );
  }

  Widget _toolButton({
    required Key key,
    required String label,
    required String tooltip,
    required bool selected,
    required VoidCallback? onPressed,
  }) {
    final style = OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      minimumSize: const Size(0, 32),
      visualDensity: VisualDensity.compact,
    );
    return Tooltip(
      message: tooltip,
      child: selected
          ? FilledButton(
              key: key,
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: const Size(0, 32),
                visualDensity: VisualDensity.compact,
              ),
              child: Text(label, style: const TextStyle(fontSize: 11)),
            )
          : OutlinedButton(
              key: key,
              onPressed: onPressed,
              style: style,
              child: Text(label, style: const TextStyle(fontSize: 11)),
            ),
    );
  }
}
