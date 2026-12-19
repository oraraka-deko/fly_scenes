import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Dark studio backdrop and an editor grid that stays on the world origin.
///
/// The skybox is only the visible background. Image-based lighting stays on
/// the scene's own environment, so the gradient does not relight the model.
/// The grid is its own node, not a child of an imported model.
class EditorViewportEnvironment {
  EditorViewportEnvironment(this.scene);

  final Scene scene;
  Node? grid;
  final List<PolylineGeometry> _lines = [];
  bool _attached = false;

  /// Builds the sky and the grid. Call after [Scene.initializeStaticResources].
  void attach() {
    if (_attached) return;
    _attached = true;
    scene.skybox = Skybox(
      GradientSkySource(
        zenithColor: vm.Vector3(0.10, 0.12, 0.18),
        horizonColor: vm.Vector3(0.25, 0.27, 0.31),
        groundColor: vm.Vector3(0.12, 0.13, 0.16),
        // The gradient is the backdrop. A sun disk would punch a bright spot
        // through an otherwise neutral studio sky.
        sunColor: vm.Vector3.zero(),
        sunSharpness: 1,
      ),
    );
    final root = _buildGrid();
    grid = root;
    scene.add(root);
  }

  /// Regenerates screen-space line thickness for the current view.
  void update(Camera camera, Size viewportSize) {
    if (viewportSize.width <= 0 || viewportSize.height <= 0) return;
    for (final line in _lines) {
      line.updateForCamera(camera, viewportSize);
    }
  }

  Node _buildGrid() {
    const extent = 10.0;
    const step = 1.0;
    final root = Node(name: 'Grid')..raycastable = false;
    for (var i = -extent; i <= extent + 1e-6; i += step) {
      final onAxis = i.abs() < 1e-6;
      root.add(
        _line(
          vm.Vector3(-extent, 0, i),
          vm.Vector3(extent, 0, i),
          onAxis
              ? vm.Vector4(0.45, 0.28, 0.28, 1)
              : vm.Vector4(0.22, 0.23, 0.26, 1),
        ),
      );
      root.add(
        _line(
          vm.Vector3(i, 0, -extent),
          vm.Vector3(i, 0, extent),
          onAxis
              ? vm.Vector4(0.28, 0.34, 0.48, 1)
              : vm.Vector4(0.22, 0.23, 0.26, 1),
        ),
      );
    }
    return root;
  }

  Node _line(vm.Vector3 a, vm.Vector3 b, vm.Vector4 color) {
    final geometry = PolylineGeometry(
      [a, b],
      width: 1,
      widthMode: PolylineWidthMode.screenPixels,
    );
    _lines.add(geometry);
    final material = UnlitMaterial()
      ..baseColorFactor = color
      ..depthLayer = 1;
    return Node(mesh: Mesh(geometry, material))..raycastable = false;
  }
}
