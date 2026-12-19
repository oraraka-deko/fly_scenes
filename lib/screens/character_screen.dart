import 'package:flutter_scene/scene.dart';
import 'package:flutter_scene/physics.dart' as physics;
import 'package:flutter_scene_input/flutter_scene_input.dart';
import 'package:flutter_scene_box3d/flutter_scene_box3d.dart';
import 'package:material_ui/material_ui.dart' hide Animation;
import 'package:vector_math/vector_math.dart' as vm;

import 'package:file_selector/file_selector.dart';

import '../character_material_fix.dart';
import '../components/character_controller_component.dart';
import '../components/rigid_body_component.dart';
import '../controllers/animation_playback_controller.dart';
import '../controllers/scene_selection.dart';
import '../controllers/transform_editor_controller.dart';
import '../controllers/viewport_camera_controller.dart';
import '../model_file_loader.dart';
import '../models/node_managing_model.dart';
import '../viewport/editor_environment.dart';
import '../viewport/hierarchy.dart';
import '../widgets/animation_bar.dart';
import '../widgets/nav_gizmo.dart';
import '../widgets/open_model_bar.dart';
import '../widgets/outliner_panel.dart';
import '../widgets/transform_panel.dart';
import '../widgets/view_toolbar.dart';
import '../widgets/viewport_input.dart';

const String kModelAsset = 'assets/models/Character_All_Animations.glb';
const String kBundledModelName = 'Character_All_Animations.glb';

const XTypeGroup _kModelTypeGroup = XTypeGroup(
  label: 'glTF model',
  extensions: ['glb', 'gltf'],
);

/// Single-screen character viewer: scene viewport with a Unity-style camera,
/// a transform gizmo on the model rig, and an animation bar.
class CharacterScreen extends StatefulWidget {
  const CharacterScreen({super.key});

  @override
  State<CharacterScreen> createState() => _CharacterScreenState();
}

class _CharacterScreenState extends State<CharacterScreen> {
  final Scene _scene = Scene();
  final Map<Node, Node> _imports = {};
  final Set<Node> _groups = {};
  final Map<Node, NodeManagingModel> _nodeManagingModels = {};

  late final Node _cameraNode;
  late final ViewportCameraController _cameraController;
  late final Camera _camera;
  late final AnimationPlaybackController _playback;
  late final SceneSelectionController _selection;
  late final EditorViewportEnvironment _environment;
  final ValueNotifier<int> _repaintTick = ValueNotifier<int>(0);
  bool _lightVisible = true;
  double _lightIntensity = 3;
  bool _testRunning = false;
  bool _testStarting = false;
  bool _physicsBackendReady = false;
  Future<void>? _physicsBackendInitialization;
  physics.PhysicsWorld? _physicsWorld;
  physics.RigidBody? _groundBody;
  physics.Collider? _groundCollider;
  final Map<RigidBodyComponent, Node> _rigidBodyPreviews = {};

  Node? _animationHost;
  InputHost? _inputHost;
  ContextEntry? _characterActionContext;
  TransformEditorController? _editor;
  Node? _ground;
  List<ModelAnimationEntry> _animations = const [];
  String? _selectedAnimation;
  String _sourceName = kBundledModelName;
  bool _loading = true;
  bool _opening = false;
  String? _error;
  int _loadGeneration = 0;
  Size _viewportSize = Size.zero;

  static final double _fovY = 50 * vm.degrees2Radians;

  @override
  void initState() {
    super.initState();
    _selection = SceneSelectionController();
    _environment = EditorViewportEnvironment(_scene);
    _setupCamera();
    _buildEnvironment();
    _playback = AnimationPlaybackController();
    _selection.addListener(_onSelection);
    _loadCharacter();
  }

  @override
  void dispose() {
    _selection.removeListener(_onSelection);
    _repaintTick.dispose();
    _testRunning = false;
    _setCharacterControllersRuntimeActive(false);
    _stopPhysicsSimulation();
    for (final preview in _rigidBodyPreviews.values.toList()) {
      preview.parent?.remove(preview);
    }
    _rigidBodyPreviews.clear();
    _selection.dispose();
    _editor?.dispose();
    _playback.dispose();
    _characterActionContext?.remove();
    final inputHost = _inputHost;
    if (inputHost != null) _scene.removeTickListener(inputHost);
    for (final model in _nodeManagingModels.values) {
      model.removeListener(_onManagedNodeChanged);
      model.dispose();
    }
    super.dispose();
  }

  void _setupCamera() {
    _cameraNode = Node(name: 'Camera');
    final cameraComponent = CameraComponent(
      projection: PerspectiveProjection(fovRadiansY: _fovY),
    );
    _cameraNode.addComponent(cameraComponent);
    _cameraController = ViewportCameraController(
      pivot: vm.Vector3(0, 1.4, 0),
      yaw: 0.35,
      pitch: 0.25,
      distance: 6.5,
      minDistance: 0.5,
      maxDistance: 40,
      fovYRadians: _fovY,
    );
    _cameraNode.addComponent(_cameraController);
    _camera = cameraComponent.toCamera();
    _scene.add(_cameraNode);
    // The orbit controller owns this transform every frame.
    _selection.setLocked(_cameraNode, true);
  }

  void _buildEnvironment() {
    // Key light with shadows.
    _scene.directionalLight = DirectionalLight(
      direction: vm.Vector3(-0.4, -1.0, -0.3),
      intensity: _lightIntensity,
      castsShadow: true,
    );

    // Polished showcase look.
    _scene.environmentSettings = EnvironmentSettings(
      toneMapping: ToneMappingMode.aces,
      exposure: 1.0,
      bloomEnabled: true,
      bloomThreshold: 1.1,
      bloomIntensity: 0.2,
      ambientOcclusionEnabled: true,
      ambientOcclusionMethod: AmbientOcclusionMethod.groundTruth,
      ambientOcclusionIntensity: 1.0,
      vignetteEnabled: true,
      vignetteIntensity: 0.25,
    );

    // Ground plane so shadows have something to land on. Placed at the
    // character's feet once the model loads.
    _ground = Node(
      name: 'Ground',
      mesh: Mesh(
        PlaneGeometry(width: 20, depth: 20),
        PhysicallyBasedMaterial()
          ..baseColorFactor = vm.Vector4(0.18, 0.19, 0.22, 1),
      ),
    )..raycastable = false;
    _scene.add(_ground!);
    _selection.setLocked(_ground!, true);
  }

  void _setLightVisible(bool visible) {
    final light = _scene.directionalLight;
    if (light == null) return;
    if (visible) {
      light.intensity = _lightIntensity;
    } else {
      _lightIntensity = light.intensity == 0
          ? _lightIntensity
          : light.intensity;
      light.intensity = 0;
    }
    setState(() => _lightVisible = visible);
  }

  Future<void> _loadCharacter() async {
    final generation = ++_loadGeneration;
    try {
      // Wait for engine resources, then load the packed model.
      await Scene.initializeStaticResources();
      _attachInput();
      _environment.attach();
      final model = await loadScene(kModelAsset);
      if (!mounted || generation != _loadGeneration) return;
      _mountModel(model, sourceName: kBundledModelName);
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _openModelFile() async {
    final file = await openFile(
      acceptedTypeGroups: const [_kModelTypeGroup],
      confirmButtonText: 'Open',
    );
    if (file == null || !mounted) return;
    if (file.path.isEmpty) {
      setState(() {
        _error = 'This platform did not provide a file path.';
      });
      return;
    }

    final generation = ++_loadGeneration;
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      await Scene.initializeStaticResources();
      _attachInput();
      _environment.attach();
      final model = await loadModelFromPath(file.path);
      if (!mounted || generation != _loadGeneration) return;
      _mountModel(model, sourceName: file.name);
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _opening = false;
        _error = e.toString();
      });
    }
  }

  /// Adds [model] beside any models already in the scene.
  ///
  /// The importer root stays parented under a wrapper. Replacing its
  /// transform would drop the runtime glTF handedness flip.
  void _mountModel(Node model, {required String sourceName}) {
    if (modelUsesCutoutCharacterMaterials(model)) {
      correctCharacterMaterials(model);
    }

    final first = _imports.isEmpty;
    final wrapper = Node(name: _uniqueName(sourceName));
    wrapper.add(model);
    _scene.add(wrapper);
    _imports[wrapper] = model;
    _editor ??= TransformEditorController(wrapper);
    _editor!.isNodeLocked = _selection.isLocked;
    _sourceName = sourceName;
    _selection.select(wrapper);

    final bounds = wrapper.combinedWorldBounds;
    if (bounds != null) {
      _cameraController.frame(bounds, margin: 1.35);
      if (first) {
        _ground!.position = vm.Vector3(0, bounds.min.y, 0);
      }
    }
    if (first) _cameraController.captureResetPose();

    setState(() {
      _loading = false;
      _opening = false;
      _error = null;
    });
  }

  void _attachClip(Node model, Animation animation) {
    final clip = model.createAnimationClip(animation);
    _playback.attachClip(clip, loop: true);
  }

  void _playAnimation(String label) {
    final selectedNode = _selection.primary;
    final characterController = selectedNode == null
        ? null
        : _characterControllerFor(selectedNode);
    if (_testRunning &&
        characterController?.enabled == true &&
        characterController!.drivesAnimations) {
      return;
    }
    final model = _animationHost;
    if (model == null) return;
    ModelAnimationEntry? entry;
    for (final candidate in _animations) {
      if (candidate.label == label) {
        entry = candidate;
        break;
      }
    }
    if (entry == null) return;
    _attachClip(model, entry.animation);
    setState(() => _selectedAnimation = label);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                if (size.width.isFinite && size.height.isFinite) {
                  _viewportSize = size;
                  _cameraController.viewportSize = size;
                }
                return _buildViewport();
              },
            ),
          ),
          // Overlay panels sit above the viewport input router and consume
          // their own pointer and keyboard events.
          Positioned(
            top: 12,
            left: 12,
            child: _PanelHitBox(
              child: OpenModelBar(
                fileName: () {
                  final name = _selection.primary?.name.trim() ?? '';
                  return name.isEmpty ? _sourceName : name;
                }(),
                animationCount: _animations.length,
                busy: _opening,
                onOpen: _openModelFile,
                error: _imports.isEmpty ? null : _error,
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: _PanelHitBox(
              child: ViewToolbar(
                controller: _cameraController,
                editor: _transformEditor,
                onFrame: _frameModel,
                isTestRunning: _testRunning,
                isTestStarting: _testStarting,
                canRunTest: _imports.isNotEmpty,
                onToggleTest: _toggleTestMode,
              ),
            ),
          ),
          Positioned(
            top: 188,
            right: 12,
            child: _PanelHitBox(
              child: TransformPanel(
                controller: _transformEditor,
                nodeModel: _nodeManagingModelFor(_selection.primary),
              ),
            ),
          ),
          Positioned(
            top: 64,
            right: 16,
            child: NavGizmo(
              controller: _cameraController,
              repaint: _repaintTick,
            ),
          ),
          Positioned(
            top: 108,
            left: 12,
            bottom: 76,
            child: _PanelHitBox(
              child: OutlinerPanel(
                selection: _selection,
                roots: _outlineRoots(),
                groups: _groups,
                models: _imports.keys.toSet(),
                isProtected: _isEditorNode,
                lightVisible: _lightVisible,
                onLightVisible: _setLightVisible,
                onAddGroup: _addGroup,
                onDelete: _deleteSelected,
                onRename: _renameNode,
                onDeleteNode: (node) => _deleteNodes([node]),
                onReparent: _reparent,
              ),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              top: false,
              child: _PanelHitBox(
                child: AnimationBar(
                  controller: _playback,
                  animationNames: [
                    for (final entry in _animations) entry.label,
                  ],
                  selectedAnimation: _selectedAnimation,
                  onAnimationSelected: _playAnimation,
                ),
              ),
            ),
          ),
          if (_imports.isEmpty && _error != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Card(
                    color: Colors.red.withValues(alpha: 0.85),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('Failed to load model:\n$_error'),
                    ),
                  ),
                ),
              ),
            )
          else if (_imports.isEmpty && _loading)
            const Positioned.fill(
              child: IgnorePointer(
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildViewport() {
    return InputListener(
      child: ViewportInput(
        controller: _cameraController,
        editor: _transformEditor,
        camera: _camera,
        viewportSize: _viewportSize,
        repaint: _repaintTick,
        onFrame: _frameModel,
        onSelect: _selectAt,
        child: SceneView(
          _scene,
          camera: _camera,
          onTick: (_, _) {
            _updateRigidBodyPreviews();
            _repaintTick.value++;
          },
        ),
      ),
    );
  }

  List<Node> _outlineRoots() {
    final roots = <Node>[_cameraNode];
    final ground = _ground;
    if (ground != null) roots.add(ground);
    for (final child in _scene.root.children) {
      if (identical(child, _cameraNode) ||
          identical(child, ground) ||
          _rigidBodyPreviews.containsValue(child)) {
        continue;
      }
      roots.add(child);
    }
    return roots;
  }

  TransformEditorController? get _transformEditor {
    if (_selection.primary == null) return null;
    for (final node in _selection.selected) {
      if (!_selection.isLocked(node)) return _editor;
    }
    return null;
  }

  bool _isEditorNode(Node node) {
    return identical(node, _cameraNode) || identical(node, _ground);
  }

  NodeManagingModel? _nodeManagingModelFor(Node? node) {
    if (node == null) return null;
    return _nodeManagingModels.putIfAbsent(node, () {
      final model = NodeManagingModel(node)..addListener(_onManagedNodeChanged);
      return model;
    });
  }

  void _onManagedNodeChanged() {
    _setCharacterControllersRuntimeActive(_testRunning);
    _setRigidBodyComponentsPhysicsActive(_testRunning);
    _syncRigidBodyPreviews();
    _syncAnimations();
    if (mounted) setState(() {});
  }

  Future<void> _toggleTestMode() async {
    if (_testStarting) return;
    if (_testRunning) {
      _testRunning = false;
      _setCharacterControllersRuntimeActive(false);
      _stopPhysicsSimulation();
      _syncAnimations();
      if (mounted) setState(() {});
    } else {
      setState(() => _testStarting = true);
      try {
        await _ensurePhysicsBackend();
        if (!mounted) return;
        _startPhysicsSimulation();
        _setRigidBodyComponentsPhysicsActive(true);
        _testRunning = true;
        _error = null;
        _setCharacterControllersRuntimeActive(true);
        _syncAnimations();
      } catch (error) {
        _testRunning = false;
        _setCharacterControllersRuntimeActive(false);
        _stopPhysicsSimulation();
        _error = 'Could not start physics test: $error';
      } finally {
        _testStarting = false;
        if (mounted) setState(() {});
      }
    }
  }

  Future<void> _ensurePhysicsBackend() async {
    if (_physicsBackendReady) return;
    final initialization = _physicsBackendInitialization ??=
        Box3dPhysicsWorld.ensureInitialized();
    await initialization;
    _physicsBackendReady = true;
  }

  void _startPhysicsSimulation() {
    if (!_physicsBackendReady) {
      throw StateError('The physics backend is not initialized');
    }

    final world = physics.PhysicsWorld(
      Box3dPhysicsWorld(gravity: vm.Vector3(0, -9.81, 0)),
    );
    _physicsWorld = world;
    var started = false;
    try {
      _scene.root.addComponent(world);
      _attachGroundPhysics();
      started = true;
    } finally {
      if (!started) _stopPhysicsSimulation();
    }
  }

  void _attachGroundPhysics() {
    final ground = _ground;
    if (ground == null) throw StateError('The scene ground is unavailable');

    final body = physics.RigidBody(type: physics.BodyType.fixed);
    _groundBody = body;
    ground.addComponent(body);

    final collider = physics.Collider(
      shape: physics.BoxShape(halfExtents: vm.Vector3(10, 0.05, 10)),
      localPose: vm.Matrix4.translation(vm.Vector3(0, -0.05, 0)),
    );
    _groundCollider = collider;
    ground.addComponent(collider);
  }

  void _stopPhysicsSimulation() {
    _setRigidBodyComponentsPhysicsActive(false);
    _removeGroundPhysics();

    final world = _physicsWorld;
    _physicsWorld = null;
    if (world == null) return;
    final wasMounted = world.isMounted;
    if (world.isAttached) _scene.root.removeComponent(world);
    if (!wasMounted) world.simulation.dispose();
  }

  void _removeGroundPhysics() {
    final ground = _ground;
    if (ground == null) return;
    final collider = _groundCollider;
    if (collider != null && collider.isAttached) {
      ground.removeComponent(collider);
    }
    final body = _groundBody;
    if (body != null && body.isAttached) ground.removeComponent(body);
    _groundCollider = null;
    _groundBody = null;
  }

  void _setRigidBodyComponentsPhysicsActive(bool active) {
    void visit(Node node) {
      for (final component
          in node.getComponents<RigidBodyComponent>().toList()) {
        component.setPhysicsActive(active);
      }
      for (final child in node.children.toList()) {
        visit(child);
      }
    }

    visit(_scene.root);
  }

  void _syncRigidBodyPreviews() {
    final visibleComponents = <RigidBodyComponent>{};
    void visit(Node node) {
      for (final component
          in node.getComponents<RigidBodyComponent>().toList()) {
        if (component.previewCollider) visibleComponents.add(component);
      }
      for (final child in node.children.toList()) {
        visit(child);
      }
    }

    visit(_scene.root);
    for (final entry in _rigidBodyPreviews.entries.toList()) {
      if (visibleComponents.contains(entry.key)) continue;
      entry.value.parent?.remove(entry.value);
      _rigidBodyPreviews.remove(entry.key);
    }
    for (final component in visibleComponents) {
      final preview = _rigidBodyPreviews.putIfAbsent(
        component,
        () => _createRigidBodyPreview(component),
      );
      if (preview.parent == null) _scene.root.add(preview);
      _updateRigidBodyPreviewTransform(component, preview);
    }
  }

  void _updateRigidBodyPreviews() {
    for (final entry in _rigidBodyPreviews.entries.toList()) {
      _updateRigidBodyPreviewTransform(entry.key, entry.value);
    }
  }

  Node _createRigidBodyPreview(RigidBodyComponent component) {
    final material = UnlitMaterial()
      ..alphaMode = AlphaMode.blend
      ..displayReferred = true
      ..depthLayer = 1
      ..baseColorFactor = vm.Vector4(0.1, 0.65, 1, 0.5);
    return Node(
      name: '${component.node.name} Collider Preview',
      mesh: Mesh(CuboidGeometry(vm.Vector3.all(1)), material),
    )..raycastable = false;
  }

  void _updateRigidBodyPreviewTransform(
    RigidBodyComponent component,
    Node preview,
  ) {
    final ownerTransform = component.node.globalTransform;
    final bodyPose = vm.Matrix4.compose(
      ownerTransform.getTranslation(),
      vm.Quaternion.fromRotation(ownerTransform.getRotation()),
      vm.Vector3.all(1),
    );
    final halfExtents = component.halfExtents;
    preview.globalTransform = bodyPose
      ..multiply(vm.Matrix4.translation(component.colliderCenter))
      ..multiply(
        vm.Matrix4.diagonal3(
          vm.Vector3(halfExtents.x * 2, halfExtents.y * 2, halfExtents.z * 2),
        ),
      );
  }

  void _setCharacterControllersRuntimeActive(bool active) {
    void visit(Node node) {
      for (final component
          in node.getComponents<CharacterControllerComponent>().toList()) {
        component.setRuntimeActive(active);
      }
      for (final child in node.children.toList()) {
        visit(child);
      }
    }

    visit(_scene.root);
  }

  CharacterControllerComponent? _characterControllerFor(Node node) {
    for (Node? current = node; current != null; current = current.parent) {
      final component = current.getComponent<CharacterControllerComponent>();
      if (component?.enabled == true) return component;
    }

    CharacterControllerComponent? found;
    void walk(Node current) {
      if (found != null) return;
      final component = current.getComponent<CharacterControllerComponent>();
      if (component?.enabled == true) {
        found = component;
        return;
      }
      for (final child in current.children) {
        walk(child);
      }
    }

    walk(node);
    return found;
  }

  bool _canRemove(Node node) => !_isEditorNode(node) && !node.isJoint;

  Node _editableNode(Node node) {
    for (final entry in _imports.entries) {
      if (identical(node, entry.value)) return entry.key;
    }
    return node;
  }

  Node? _animationNodeFor(Node node) {
    var current = node;
    while (true) {
      final imported = _imports[current];
      if (imported != null) return imported;
      for (final entry in _imports.entries) {
        if (identical(current, entry.value) ||
            isInSubtree(current, entry.value)) {
          return entry.value;
        }
      }
      final parent = current.parent;
      if (parent == null) return null;
      current = parent;
    }
  }

  void _onSelection() {
    _applySelection();
    _syncAnimations();
    if (mounted) setState(() {});
  }

  void _applySelection() {
    final editor = _editor;
    if (editor == null) return;
    final nodes = <Node>[];
    for (final node in _selection.selected) {
      if (_selection.isLocked(node)) continue;
      final editable = _editableNode(node);
      if (_isEditorNode(editable)) continue;
      if (!nodes.any((candidate) => identical(candidate, editable))) {
        nodes.add(editable);
      }
    }
    if (nodes.isEmpty) return;
    editor.setGroup(nodes.last, nodes);
  }

  void _syncAnimations() {
    final primary = _selection.primary;
    if (primary == null) return;
    final host = _animationNodeFor(primary);
    if (host == null) return;
    final characterController = _characterControllerFor(primary);
    if (_testRunning && characterController?.drivesAnimations == true) {
      _detachClip();
      _animationHost = host;
      _animations = const [];
      _selectedAnimation = null;
      return;
    }
    if (identical(host, _animationHost) && _animations.isNotEmpty) return;
    _detachClip();
    _animationHost = host;
    final animations = listModelAnimations(host);
    final first = preferredAnimation(animations);
    _animations = animations;
    if (first != null) {
      _selectedAnimation = first.label;
      _attachClip(host, first.animation);
    } else {
      _selectedAnimation = null;
    }
  }

  void _attachInput() {
    if (_inputHost != null) return;
    _inputHost = _scene.attachInput();
    final player = InputSystem.instance.defaultPlayer;
    if (!player.contexts.contains(DefaultActions.character)) {
      _characterActionContext = player.contexts.push(DefaultActions.character);
    }
  }

  void _detachClip() {
    final host = _animationHost;
    final clip = _playback.clip;
    if (host != null && clip != null) {
      host.removeAnimationClip(clip);
    }
    _playback.clearClip();
  }

  void _selectAt(Offset local, {required bool extend}) {
    if (_viewportSize.width <= 0 || _viewportSize.height <= 0) return;
    final ray = _camera.screenPointToRay(
      vm.Vector2(local.dx, local.dy),
      Size2D(_viewportSize.width, _viewportSize.height),
    );
    final hit = _scene.raycast(
      ray,
      where: (node) => !_selection.isLocked(node),
    );
    if (hit == null) {
      if (!extend) _selection.clear();
      return;
    }
    _selection.select(_editableNode(hit.node), additive: extend);
  }

  void _frameModel() {
    final editor = _transformEditor;
    if (editor == null) {
      _cameraController.resetView();
      return;
    }
    final bounds = editor.rig.combinedWorldBounds;
    if (bounds == null) {
      _cameraController.resetView();
      return;
    }
    _cameraController.frame(bounds, margin: 1.35);
  }

  String _uniqueName(String desired) {
    final names = <String>[];
    void walk(Node node) {
      names.add(node.name);
      for (final child in node.children) {
        walk(child);
      }
    }

    walk(_scene.root);
    return uniqueNodeName(desired, names);
  }

  void _addGroup() {
    final primary = _selection.primary;
    Node? parent;
    if (primary != null &&
        !_isEditorNode(primary) &&
        !primary.isJoint &&
        !_isEditorNode(_editableNode(primary))) {
      parent = _editableNode(primary);
      if (parent.isJoint) parent = null;
    }
    final group = Node(name: _uniqueName('Group'));
    _groups.add(group);
    if (parent == null) {
      _scene.add(group);
    } else {
      parent.add(group);
    }
    _selection.select(group);
  }

  Future<void> _renameNode(Node node) async {
    if (_isEditorNode(node)) return;
    final controller = TextEditingController(text: node.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Rename'),
          content: TextField(
            controller: controller,
            autofocus: true,
            onSubmitted: (value) => Navigator.pop(context, value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Rename'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (!mounted || name == null) return;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    node.name = trimmed;
    setState(() {});
  }

  void _deleteSelected() => _deleteNodes(_selection.selected);

  void _deleteNodes(Iterable<Node> nodes) {
    final doomed = <Node>[];
    for (final node in nodes) {
      final target = _editableNode(node);
      if (!_canRemove(target)) continue;
      if (doomed.any((existing) => identical(existing, target))) continue;
      doomed.add(target);
    }
    if (doomed.isEmpty) return;
    final top = [
      for (final node in doomed)
        if (!doomed.any(
          (other) => !identical(other, node) && isInSubtree(node, other),
        ))
          node,
    ];
    for (final node in top) {
      _detachNode(node);
    }
    setState(() {});
  }

  void _detachNode(Node node) {
    final host = _animationHost;
    if (host != null && (identical(host, node) || isInSubtree(host, node))) {
      _detachClip();
      _animationHost = null;
      _animations = const [];
      _selectedAnimation = null;
    }
    _selection.discardSubtree(node);
    _forget(node);
    node.parent?.remove(node);
    _syncRigidBodyPreviews();
  }

  void _forget(Node node) {
    _nodeManagingModels.remove(node)?.dispose();
    _imports.remove(node);
    _groups.remove(node);
    for (final child in node.children) {
      _forget(child);
    }
  }

  void _reparent(Node node, Node? parent) {
    final movable = _editableNode(node);
    if (movable.isJoint || (parent != null && parent.isJoint)) return;
    final moved = reparentNode(
      node: movable,
      parent: parent == null ? null : _editableNode(parent),
      worldRoot: _scene.root,
      isProtected: _isEditorNode,
    );
    if (moved) setState(() {});
  }
}

/// Makes a panel's whole card area hit-testable so pointer events over it
/// (including wheel scrolls on its padding) never fall through to the
/// viewport behind it.
class _PanelHitBox extends StatelessWidget {
  const _PanelHitBox({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(behavior: HitTestBehavior.opaque, child: child);
  }
}
