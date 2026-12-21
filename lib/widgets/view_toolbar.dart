import 'package:material_ui/material_ui.dart';

import '../controllers/transform_editor_controller.dart';
import '../controllers/viewport_camera_controller.dart';
import '../gizmo/gizmo.dart';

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
    required this.inspectorOpen,
    required this.onToggleInspector,
  });

  final ViewportCameraController controller;
  final TransformEditorController? editor;
  final VoidCallback onFrame;
  final bool isTestRunning;
  final bool isTestStarting;
  final bool canRunTest;
  final VoidCallback onToggleTest;
  final bool inspectorOpen;
  final VoidCallback onToggleInspector;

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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Wrap(
          spacing: 2,
          runSpacing: 2,
          alignment: WrapAlignment.center,
          children: [
            _button(
              key: const ValueKey('view-tool-move'),
              tooltip: 'Move (W)',
              icon: Icons.open_with,
              selected: editor?.mode == GizmoMode.move,
              onPressed: editor == null
                  ? null
                  : () => editor.mode = GizmoMode.move,
            ),
            _button(
              key: const ValueKey('view-tool-rotate'),
              tooltip: 'Rotate (E)',
              icon: Icons.rotate_right,
              selected: editor?.mode == GizmoMode.rotate,
              onPressed: editor == null
                  ? null
                  : () => editor.mode = GizmoMode.rotate,
            ),
            _button(
              key: const ValueKey('view-tool-scale'),
              tooltip: 'Scale (R)',
              icon: Icons.open_in_full,
              selected: editor?.mode == GizmoMode.scale,
              onPressed: editor == null
                  ? null
                  : () => editor.mode = GizmoMode.scale,
            ),
            _button(
              key: const ValueKey('view-frame'),
              tooltip: 'Frame selection (F)',
              icon: Icons.center_focus_strong,
              onPressed: onFrame,
            ),
            _button(
              key: const ValueKey('view-reset'),
              tooltip: 'Reset view',
              icon: Icons.restart_alt,
              onPressed: controller.resetView,
            ),
            _button(
              key: const ValueKey('view-inspector'),
              tooltip: inspectorOpen ? 'Hide inspector' : 'Show inspector',
              icon: Icons.account_tree_outlined,
              selected: inspectorOpen,
              onPressed: onToggleInspector,
            ),
            _button(
              key: const ValueKey('view-run-test'),
              tooltip: isTestRunning
                  ? 'Stop test'
                  : isTestStarting
                  ? 'Preparing test'
                  : 'Run test',
              icon: isTestRunning
                  ? Icons.stop
                  : isTestStarting
                  ? null
                  : Icons.play_arrow,
              selected: isTestRunning,
              onPressed: isTestStarting
                  ? null
                  : canRunTest || isTestRunning
                  ? onToggleTest
                  : null,
              child: isTestStarting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _button({
    required Key key,
    required String tooltip,
    required IconData? icon,
    required VoidCallback? onPressed,
    bool selected = false,
    Widget? child,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      isSelected: selected,
      constraints: const BoxConstraints.tightFor(width: 40, height: 40),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      icon: child ?? Icon(icon),
      selectedIcon: child ?? Icon(icon),
      onPressed: onPressed,
    );
  }
}
