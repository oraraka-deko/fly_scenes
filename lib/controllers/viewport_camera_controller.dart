// ignore_for_file: prefer_initializing_formals
import 'dart:math' as math;

import 'package:flutter/services.dart'
    show LogicalKeyboardKey, KeyEvent, KeyDownEvent, KeyRepeatEvent, KeyUpEvent, Offset;
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Unity Scene-view style camera controller.
///
/// The camera rides an orbit around [pivot] described by [yaw], [pitch] and
/// [distance] (same spherical convention as `OrbitCameraController`), with
/// immediate (non-eased) motion. Intents are called directly by the viewport
/// input router:
///
/// * [orbitBy] rotates around the pivot.
/// * [panBy] moves the pivot and eye together in the view plane.
/// * [zoomBy] changes the distance exponentially.
/// * [beginLook] / [look] / [endLook] free-look from the current eye while
///   re-anchoring the pivot along the new view direction, so releasing RMB
///   leaves the camera exactly where it was and orbit continues around the
///   new pivot.
/// * [setHeldKey] drives the fly keys while looking.
/// * [frame] fits an AABB and [captureResetPose] / [resetView] restore the
///   initial framed pose.
class ViewportCameraController extends CameraController {
  ViewportCameraController({
    vm.Vector3? pivot,
    double yaw = 0.0,
    double pitch = 0.25,
    double distance = 6.5,
    this.minDistance = 0.5,
    this.maxDistance = 40.0,
    this.fovYRadians = 50 * vm.degrees2Radians,
    this.flySpeed = 3.0,
    this.flyBoostMultiplier = 4.0,
    this.lookSensitivity = 0.005,
    this.orbitSensitivity = 0.005,
    this.zoomSensitivity = 1 / 300,
  }) : _pivot = (pivot ?? vm.Vector3.zero()).clone(),
       _yaw = yaw,
       _pitch = _clampPitchValue(pitch),
       _distance = distance.clamp(minDistance, maxDistance).toDouble(),
       super(smoothing: 0.0);

  /// Pitch is clamped just short of straight up/down so the view never flips
  /// over the poles and the screen-right vector stays well defined.
  static const double pitchLimit = math.pi / 2 - 0.05;

  static const double maxScrollStep = 240.0;

  final double minDistance;
  final double maxDistance;
  final double fovYRadians;

  /// Fly speed in world units per second (constant, independent of distance).
  double flySpeed;
  double flyBoostMultiplier;

  /// Radians of look rotation per logical pixel of RMB drag.
  double lookSensitivity;

  /// Radians of orbit rotation per logical pixel of Alt+LMB drag.
  double orbitSensitivity;

  /// Distance exponent per wheel delta pixel (1/300 -> one 120 px notch is
  /// roughly a 1.5x zoom step).
  double zoomSensitivity;

  vm.Vector3 _pivot;
  double _yaw;
  double _pitch;
  double _distance;

  bool _looking = false;
  vm.Vector3? _lookEye;
  final Set<LogicalKeyboardKey> _heldKeys = {};

  ({vm.Vector3 pivot, double yaw, double pitch, double distance})? _resetPose;

  static double _clampPitchValue(double value) =>
      value.clamp(-pitchLimit, pitchLimit).toDouble();

  /// Orbit pivot (a copy).
  vm.Vector3 get pivot => _pivot.clone();

  /// Orbit yaw (azimuth) in radians.
  double get yaw => _yaw;

  /// Orbit pitch (elevation) in radians, clamped to ±[pitchLimit].
  double get pitch => _pitch;

  /// Distance from the eye to the pivot.
  double get distance => _distance;

  /// Whether a free-look session (RMB held) is active.
  bool get isLooking => _looking;

  /// World-space eye position derived from pivot/yaw/pitch/distance.
  vm.Vector3 get eye {
    final horizontal = math.cos(_pitch) * _distance;
    return _pivot +
        vm.Vector3(-math.sin(_yaw), 0.0, math.cos(_yaw)) * horizontal +
        vm.Vector3(0.0, math.sin(_pitch) * _distance, 0.0);
  }

  /// Unit direction from the eye toward the pivot.
  vm.Vector3 get forward => _forwardFor(_yaw, _pitch);

  /// Unit horizontal direction pointing to the right of the view.
  vm.Vector3 get right => forward.cross(vm.Vector3(0.0, 1.0, 0.0))..normalize();

  vm.Vector3 _forwardFor(double yaw, double pitch) {
    final cp = math.cos(pitch);
    return vm.Vector3(
      math.sin(yaw) * cp,
      -math.sin(pitch),
      -math.cos(yaw) * cp,
    );
  }

  /// Rotates the view around the pivot, keeping pivot and distance fixed.
  void orbitBy(double deltaYaw, double deltaPitch) {
    _yaw += deltaYaw;
    _pitch = _clampPitchValue(_pitch + deltaPitch);
    _syncLookEyeAfterOrbit();
    _applyToNode();
  }

  // Orbit while a look session is active cannot happen through the router;
  // keep the cached eye consistent if called directly.
  void _syncLookEyeAfterOrbit() {
    if (_lookEye != null) _lookEye = eye;
  }

  /// Pans the pivot (and eye with it) in the view plane. Pixel deltas are
  /// negated so the scene tracks the cursor: dragging right moves the camera
  /// left, dragging down moves the camera up.
  void panBy(double dxPx, double dyPx) {
    final height = viewportSize.height > 0 ? viewportSize.height : 1.0;
    final worldPerPixel = 2 * _distance * math.tan(fovYRadians / 2) / height;
    final fwd = forward;
    final rgt = fwd.cross(vm.Vector3(0.0, 1.0, 0.0))..normalize();
    final up = rgt.cross(fwd)..normalize();
    final shift = rgt * (-dxPx * worldPerPixel) + up * (dyPx * worldPerPixel);
    _pivot += shift;
    final lookEye = _lookEye;
    if (lookEye != null) _lookEye = lookEye + shift;
    _applyToNode();
  }

  /// Exponentially changes the orbit distance. Positive [scrollDelta] zooms in
  /// (distance shrinks). The delta is clamped per event to tolerate trackpads.
  void zoomBy(double scrollDelta) {
    final clamped = scrollDelta.clamp(-maxScrollStep, maxScrollStep).toDouble();
    _distance = (_distance * math.exp(-clamped * zoomSensitivity))
        .clamp(minDistance, maxDistance)
        .toDouble();
    // While looking, keep the eye fixed and slide the pivot along the view
    // ray instead of moving the eye.
    final lookEye = _lookEye;
    if (lookEye != null) _pivot = lookEye + forward * _distance;
    _applyToNode();
  }

  /// Starts an RMB free-look session, capturing the current eye. The eye stays
  /// fixed for the whole session; the pivot is re-anchored on every [look].
  void beginLook() {
    _looking = true;
    _lookEye = eye;
  }

  /// Free-look by a pixel delta while holding the eye fixed.
  void look(double dxPx, double dyPx) {
    final fixedEye = _lookEye ?? eye;
    _looking = true;
    _lookEye = fixedEye;
    _yaw += dxPx * lookSensitivity;
    _pitch = _clampPitchValue(_pitch + dyPx * lookSensitivity);
    _pivot = fixedEye + _forwardFor(_yaw, _pitch) * _distance;
    _applyToNode();
  }

  /// Ends the free-look session. The camera stays where it is and subsequent
  /// [orbitBy] calls rotate around the re-anchored pivot.
  void endLook() {
    _looking = false;
    _lookEye = null;
  }

  /// Adds or removes a held fly key. Only W/A/S/D/Q/E and Shift are honored.
  void setHeldKey(LogicalKeyboardKey key, bool held) {
    if (!isFlyKey(key)) return;
    if (held) {
      _heldKeys.add(key);
    } else {
      _heldKeys.remove(key);
    }
  }

  /// Clears all held fly keys.
  void clearHeldKeys() => _heldKeys.clear();

  /// Whether [key] participates in RMB fly mode.
  static bool isFlyKey(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.keyW ||
      key == LogicalKeyboardKey.keyA ||
      key == LogicalKeyboardKey.keyS ||
      key == LogicalKeyboardKey.keyD ||
      key == LogicalKeyboardKey.keyQ ||
      key == LogicalKeyboardKey.keyE ||
      key == LogicalKeyboardKey.shiftLeft ||
      key == LogicalKeyboardKey.shiftRight;

  @override
  bool handleKeyEvent(KeyEvent event) {
    final key = event.logicalKey;
    if (!isFlyKey(key)) return false;
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      _heldKeys.add(key);
    } else if (event is KeyUpEvent) {
      _heldKeys.remove(key);
    }
    return true;
  }

  /// Clears held keys and ends any look session (used on focus loss).
  @override
  void releaseInput() {
    clearHeldKeys();
    endLook();
  }

  /// Alias for [releaseInput] used by the viewport input router when focus is
  /// lost or the app is backgrounded.
  void releaseAll() => releaseInput();

  /// Frames [bounds]: centers the pivot on the bounds and sets the distance so
  /// the bounding sphere fits within the narrower field of view, with [margin]
  /// padding. Yaw and pitch are preserved.
  ///
  /// Note for skinned meshes: [Node.combinedWorldBounds] may reflect the
  /// bind-pose bounds rather than the current deformed pose, which is
  /// acceptable for framing.
  void frame(vm.Aabb3 bounds, {double margin = 1.35}) {
    _pivot = bounds.center.clone();
    final radius = math.max((bounds.max - bounds.min).length * 0.5, 1e-4);
    final aspect = viewportSize.height > 0 && viewportSize.width > 0
        ? viewportSize.width / viewportSize.height
        : 1.0;
    final halfFovY = fovYRadians / 2;
    final halfFovX = math.atan(math.tan(halfFovY) * aspect);
    final minSin = math.max(
      math.min(math.sin(halfFovY), math.sin(halfFovX)),
      1e-3,
    );
    _distance = (radius / minSin * margin)
        .clamp(minDistance, maxDistance)
        .toDouble();
    _applyToNode();
  }

  /// Remembers the current pose as the one [resetView] restores.
  void captureResetPose() {
    _resetPose = (
      pivot: _pivot.clone(),
      yaw: _yaw,
      pitch: _pitch,
      distance: _distance,
    );
  }

  /// Places the camera on the [side] of the pivot, looking back at it.
  ///
  /// [side] is a world-axis direction such as `+Y` for a top view. Distance
  /// and pivot stay put. Straight up and down stop just short of the pole so
  /// the view does not flip, and those two snaps also zero the yaw.
  void snapToSide(vm.Vector3 side) {
    final length = side.length;
    if (length < 1e-8) return;
    final dir = side / length;
    if (dir.y.abs() >= 0.999) {
      _pitch = dir.y > 0 ? pitchLimit : -pitchLimit;
      _yaw = 0;
    } else {
      _pitch = _clampPitchValue(math.asin(dir.y.clamp(-1.0, 1.0).toDouble()));
      // The orbit stores the eye offset as (-sin yaw, cos yaw) in XZ.
      _yaw = math.atan2(-dir.x, dir.z);
    }
    _looking = false;
    _lookEye = null;
    _applyToNode();
  }

  /// Restores the pose captured by [captureResetPose].
  void resetView() {
    final pose = _resetPose;
    if (pose == null) return;
    _pivot = pose.pivot.clone();
    _yaw = pose.yaw;
    _pitch = pose.pitch;
    _distance = pose.distance;
    _looking = false;
    _lookEye = null;
    _applyToNode();
  }


/// Touch-friendly orbit using logical drag deltas (positive dx orbits right,
  /// positive dy tilts up/down consistently with pointer motion).
  void touchOrbitBy(Offset delta, {double sensitivityScale = 1.0}) {
    orbitBy(
      -delta.dx * orbitSensitivity * sensitivityScale,
      delta.dy * orbitSensitivity * sensitivityScale,
    );
  }

  /// Touch-friendly view-plane pan from centroid movement in logical pixels.
  void touchPanBy(Offset delta, {double sensitivityScale = 1.0}) {
    panBy(delta.dx * sensitivityScale, delta.dy * sensitivityScale);
  }

  /// Applies a multiplicative pinch [scaleDelta] (e.g., `currentScale / prevScale`
  /// > 1 zooms in, < 1 zooms out) without needing synthetic wheel pixels.
  void zoomByScale(double scaleDelta) {
    if (scaleDelta <= 0 || !scaleDelta.isFinite) return;
    _distance = (_distance / scaleDelta)
        .clamp(minDistance, maxDistance)
        .toDouble();
    final lookEye = _lookEye;
    if (lookEye != null) _pivot = lookEye + forward * _distance;
    _applyToNode();
  }

  /// Touch free-look delta helper when a dedicated "Look/Fly" mode is active.
  void touchLookBy(Offset delta, {double sensitivityScale = 1.0}) {
    look(
      delta.dx * lookSensitivity * sensitivityScale,
      delta.dy * lookSensitivity * sensitivityScale,
    );
  }

  @override
  void update(double deltaSeconds) {
    final dt = clampDeltaSeconds(deltaSeconds);
    if (_heldKeys.isNotEmpty) {
      final fwd = forward;
      final rgt = right;
      final move = vm.Vector3.zero();
      if (_heldKeys.contains(LogicalKeyboardKey.keyW)) move.add(fwd);
      if (_heldKeys.contains(LogicalKeyboardKey.keyS)) move.sub(fwd);
      if (_heldKeys.contains(LogicalKeyboardKey.keyD)) move.add(rgt);
      if (_heldKeys.contains(LogicalKeyboardKey.keyA)) move.sub(rgt);
      if (_heldKeys.contains(LogicalKeyboardKey.keyE)) {
        move.add(vm.Vector3(0, 1, 0));
      }
      if (_heldKeys.contains(LogicalKeyboardKey.keyQ)) {
        move.sub(vm.Vector3(0, 1, 0));
      }
      if (move.length2 > 1e-12) {
        if (move.length2 > 1.0) move.normalize();
        final boosted =
            _heldKeys.contains(LogicalKeyboardKey.shiftLeft) ||
            _heldKeys.contains(LogicalKeyboardKey.shiftRight);
        move.scale(flySpeed * (boosted ? flyBoostMultiplier : 1.0) * dt);
        _pivot += move;
        final lookEye = _lookEye;
        if (lookEye != null) _lookEye = lookEye + move;
      }
    }
    _applyToNode();
  }

  void _applyToNode() {
    if (!isAttached) return;
    node.lookAtFrom(eye, _pivot);
  }
}
