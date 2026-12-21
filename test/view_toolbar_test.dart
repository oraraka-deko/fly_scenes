import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:fly_scenes/controllers/viewport_camera_controller.dart';
import 'package:fly_scenes/widgets/view_toolbar.dart';

void main() {
  testWidgets('Run test icon toggles to stop test', (tester) async {
    final camera = ViewportCameraController();
    var running = false;

    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => ViewToolbar(
            controller: camera,
            editor: null,
            onFrame: () {},
            isTestRunning: running,
            isTestStarting: false,
            canRunTest: true,
            onToggleTest: () => setState(() => running = !running),
            inspectorOpen: true,
            onToggleInspector: () {},
          ),
        ),
      ),
    );

    expect(find.byTooltip('Run test'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('view-run-test')));
    await tester.pump();
    expect(find.byTooltip('Stop test'), findsOneWidget);
  });
}
