import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Dark studio backdrop for the editor viewport.
///
/// The skybox is only the visible background. Image-based lighting stays on
/// the scene's own environment, so the gradient does not relight the model.
class EditorViewportEnvironment {
  EditorViewportEnvironment(this.scene);

  final Scene scene;
  bool _attached = false;

  /// Builds the sky. Call after [Scene.initializeStaticResources].
  void attach() {
    if (_attached) return;
    _attached = true;
    scene.skybox = Skybox(
      GradientSkySource(
        zenithColor: vm.Vector3(0.10, 0.12, 0.18),
        horizonColor: vm.Vector3(0.25, 0.27, 0.31),
        groundColor: vm.Vector3(0.12, 0.13, 0.16),
        sunColor: vm.Vector3.zero(),
        sunSharpness: 1,
      ),
    );
  }
}
