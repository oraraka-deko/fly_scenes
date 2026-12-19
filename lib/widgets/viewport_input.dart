import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart' show Camera;

import '../controllers/transform_editor_controller.dart';
import '../controllers/viewport_camera_controller.dart';
import '../gizmo/gizmo.dart';
import 'gizmo_overlay.dart';

/// Single pointer + keyboard router for the viewport.
///
/// Wraps the viewport stack ([child] plus the gizmo overlay) in one [Focus]
/// and [Listener]. UI panels sit above it in the screen's Stack and consume
/// their own pointer and keyboard events, so scrolling or typing over a panel
/// never reaches the camera or the gizmo.
///
/// Input mapping (Unity Scene-view style):
/// * LMB on a gizmo handle: drag the handle.
/// * Alt+LMB drag / plain LMB drag / one-finger touch drag: orbit.
/// * MMB drag: pan. Alt+MMB drag (vertical): zoom.
/// * RMB hold + drag: free look (eye fixed, pivot re-anchored).
/// * RMB hold + W/A/S/D/Q/E: fly; Shift boosts.
/// * Wheel: zoom (clamped per event).
/// * Two-finger touch: pan by focal delta + pinch zoom.
/// * W/E/R (not looking): select Move/Rotate/Scale tool.
/// * F: frame the model (or reset the view when bounds are unavailable).
class ViewportInput extends StatefulWidget {
  const ViewportInput({
    super.key,
    required this.controller,
    required this.editor,
    required this.camera,
    required this.viewportSize,
    required this.repaint,
    required this.onFrame,
    required this.child,
    this.onSelect,
  });

  final ViewportCameraController controller;
  final TransformEditorController? editor;
  final Camera camera;
  final Size viewportSize;
  final Listenable repaint;
  final VoidCallback onFrame;
  final Widget child;

  /// Called when a primary click does not drag. [extend] is set for Shift,
  /// Control, or Meta, and adds to the selection instead of replacing it.
  final void Function(Offset local, {required bool extend})? onSelect;

  @override
  State<ViewportInput> createState() => _ViewportInputState();
}

class _ViewportInputState extends State<ViewportInput>
    with WidgetsBindingObserver {
  final FocusNode _focusNode = FocusNode(debugLabel: 'ViewportInput');

  GizmoHandle? _hover;
  GizmoHandle? _active;

  // Gizmo drag session.
  int? _gizmoPointer;
  GizmoHandleGeometry? _gizmoHandle;
  GizmoMode? _gizmoDragMode;
  Offset? _gizmoPivotScreen;
  Offset? _lastGizmoPointer;

  // Mouse camera sessions.
  int? _orbitPointer;
  Offset? _orbitOrigin;
  Offset? _lastOrbitPointer;
  bool _orbitMoved = false;
  bool _orbitExtend = false;
  int? _lookPointer;
  Offset? _lastLookPointer;
  int? _panPointer;
  Offset? _lastPanPointer;
  int? _zoomDragPointer;
  double? _lastZoomDragY;

  // Touch state.
  final Map<int, Offset> _touches = {};
  int? _touchOrbitPointer;
  Offset? _lastTouchOrbitPos;
  Offset? _lastTwoFingerFocal;
  double? _lastTwoFingerDistance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant ViewportInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editor != widget.editor) {
      _endGizmoDrag();
      _hover = null;
      _active = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _releaseAll();
  }

  bool get _hasMouseSession =>
      _gizmoPointer != null ||
      _orbitPointer != null ||
      _lookPointer != null ||
      _panPointer != null ||
      _zoomDragPointer != null;

  GizmoGeometry? _computeGeometry() {
    final editor = widget.editor;
    if (editor == null) return null;
    final size = widget.viewportSize;
    if (size.width <= 0 || size.height <= 0) return null;
    return computeGizmoGeometry(
      camera: widget.camera,
      viewportSize: size,
      pivotWorld: editor.worldPosition,
      axisX: editor.axisX,
      axisY: editor.axisY,
      axisZ: editor.axisZ,
      mode: editor.mode,
    );
  }

  void _updateHover(Offset local) {
    if (widget.editor == null || _gizmoPointer != null) {
      if (_hover != null) setState(() => _hover = null);
      return;
    }
    final geometry = _computeGeometry();
    final handle = geometry == null ? null : hitTestGizmo(local, geometry);
    if (handle != _hover) setState(() => _hover = handle);
  }

  // ---------------------------------------------------------------------------
  // Pointer down
  // ---------------------------------------------------------------------------

  void _onPointerDown(PointerDownEvent event) {
    _focusNode.requestFocus();
    final local = event.localPosition;
    if (event.kind == PointerDeviceKind.touch) {
      _onTouchDown(event, local);
      return;
    }
    if (_hasMouseSession) return;
    final buttons = event.buttons;

    if ((buttons & kSecondaryButton) != 0) {
      // RMB: free look from the current eye.
      widget.controller.clearHeldKeys();
      widget.controller.beginLook();
      _lookPointer = event.pointer;
      _lastLookPointer = local;
      if (_hover != null) setState(() => _hover = null);
      return;
    }

    if ((buttons & kTertiaryButton) != 0) {
      if (HardwareKeyboard.instance.isAltPressed) {
        _zoomDragPointer = event.pointer;
        _lastZoomDragY = local.dy;
      } else {
        _panPointer = event.pointer;
        _lastPanPointer = local;
      }
      return;
    }

    if ((buttons & kPrimaryButton) != 0) {
      if (_tryStartGizmoDrag(event.pointer, local)) return;
      // Alt+LMB and plain LMB that missed the gizmo both orbit, after a
      // small dead zone so a click can select instead of nudging the view.
      _orbitPointer = event.pointer;
      _orbitOrigin = local;
      _lastOrbitPointer = local;
      _orbitMoved = false;
      _orbitExtend =
          HardwareKeyboard.instance.isShiftPressed ||
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (_hover != null) setState(() => _hover = null);
    }
  }

  bool _tryStartGizmoDrag(int pointer, Offset local) {
    final editor = widget.editor;
    if (editor == null) return false;
    final geometry = _computeGeometry();
    if (geometry == null) return false;
    final handle = hitTestGizmo(local, geometry);
    if (handle == null) return false;
    final handleGeometry = geometry.handleFor(handle);
    if (handleGeometry == null) return false;
    _gizmoPointer = pointer;
    _gizmoHandle = handleGeometry;
    _gizmoDragMode = editor.mode;
    _gizmoPivotScreen = geometry.pivot;
    _lastGizmoPointer = local;
    setState(() {
      _active = handle;
      _hover = null;
    });
    return true;
  }

  // ---------------------------------------------------------------------------
  // Pointer move
  // ---------------------------------------------------------------------------

  void _onPointerMove(PointerMoveEvent event) {
    final local = event.localPosition;
    if (event.kind == PointerDeviceKind.touch) {
      _onTouchMove(event.pointer, local);
      return;
    }
    final pointer = event.pointer;
    if (pointer == _gizmoPointer) {
      _applyGizmoDrag(local);
      return;
    }
    if (pointer == _lookPointer) {
      final last = _lastLookPointer ?? local;
      final delta = local - last;
      widget.controller.look(delta.dx, delta.dy);
      _lastLookPointer = local;
      return;
    }
    if (pointer == _orbitPointer) {
      final origin = _orbitOrigin ?? local;
      if (!_orbitMoved && (local - origin).distance < 4) return;
      _orbitMoved = true;
      final last = _lastOrbitPointer ?? local;
      _orbitByPixels(local - last);
      _lastOrbitPointer = local;
      return;
    }
    if (pointer == _panPointer) {
      final last = _lastPanPointer ?? local;
      final delta = local - last;
      widget.controller.panBy(delta.dx, delta.dy);
      _lastPanPointer = local;
      return;
    }
    if (pointer == _zoomDragPointer) {
      final lastY = _lastZoomDragY ?? local.dy;
      final dy = local.dy - lastY;
      // Dragging up (negative dy) zooms in.
      widget.controller.zoomBy(-dy);
      _lastZoomDragY = local.dy;
      return;
    }
  }

  void _orbitByPixels(Offset delta) {
    final sensitivity = widget.controller.orbitSensitivity;
    widget.controller.orbitBy(-delta.dx * sensitivity, -delta.dy * sensitivity);
  }

  void _applyGizmoDrag(Offset local) {
    final editor = widget.editor;
    final handle = _gizmoHandle;
    final mode = _gizmoDragMode;
    final last = _lastGizmoPointer;
    if (editor == null || handle == null || mode == null || last == null) {
      return;
    }
    final delta = local - last;
    switch (mode) {
      case GizmoMode.move:
        editor.translateBy(moveDeltaForDrag(handle, delta));
      case GizmoMode.scale:
        final factor = scaleFactorForDrag(handle, delta);
        if (handle.handle == GizmoHandle.uniform) {
          editor.scaleUniform(factor);
        } else if (handle.axisIndex != null) {
          editor.scaleAxis(handle.axisIndex!, factor);
        }
      case GizmoMode.rotate:
        if (handle.axisIndex != null) {
          final pivot = _gizmoPivotScreen ?? handle.start;
          final angleDelta = rotationDeltaForDrag(
            handle: handle,
            pivotScreen: pivot,
            lastPointer: last,
            pointer: local,
            cameraForward: widget.camera.forward,
          );
          editor.rotateByLocalAxis(handle.axisIndex!, angleDelta);
        }
    }
    _lastGizmoPointer = local;
  }

  // ---------------------------------------------------------------------------
  // Pointer up / cancel
  // ---------------------------------------------------------------------------

  void _onPointerUp(PointerUpEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      _onTouchUp(event.pointer, event.localPosition);
      return;
    }
    _endMousePointer(event.pointer, local: event.localPosition);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    final pointer = event.pointer;
    if (event.kind == PointerDeviceKind.touch) {
      _touches.remove(pointer);
      if (_gizmoPointer == pointer) {
        _endGizmoDrag();
      }
      if (_touchOrbitPointer == pointer) {
        _touchOrbitPointer = null;
        _lastTouchOrbitPos = null;
      }
      if (_touches.length >= 2) {
        _resetTwoFingerBaseline();
      } else {
        _lastTwoFingerFocal = null;
        _lastTwoFingerDistance = null;
        if (_touches.length == 1) {
          final remaining = _touches.entries.first;
          _touchOrbitPointer = remaining.key;
          _lastTouchOrbitPos = remaining.value;
        }
      }
      return;
    }
    _endMousePointer(pointer, local: null);
  }

  void _endMousePointer(int pointer, {Offset? local}) {
    if (pointer == _gizmoPointer) {
      _endGizmoDrag();
      if (local != null) _updateHover(local);
      return;
    }
    if (pointer == _lookPointer) {
      widget.controller.endLook();
      widget.controller.clearHeldKeys();
      _lookPointer = null;
      _lastLookPointer = null;
      return;
    }
    if (pointer == _orbitPointer) {
      final origin = _orbitOrigin;
      final moved =
          _orbitMoved ||
          (local != null && origin != null && (local - origin).distance >= 4);
      final extend = _orbitExtend;
      _orbitPointer = null;
      _orbitOrigin = null;
      _lastOrbitPointer = null;
      _orbitMoved = false;
      if (!moved && local != null) widget.onSelect?.call(local, extend: extend);
      return;
    }
    if (pointer == _panPointer) {
      _panPointer = null;
      _lastPanPointer = null;
      return;
    }
    if (pointer == _zoomDragPointer) {
      _zoomDragPointer = null;
      _lastZoomDragY = null;
      return;
    }
  }

  void _endGizmoDrag() {
    _gizmoPointer = null;
    _gizmoHandle = null;
    _gizmoDragMode = null;
    _gizmoPivotScreen = null;
    _lastGizmoPointer = null;
    if (mounted && _active != null) {
      setState(() => _active = null);
    }
  }

  // ---------------------------------------------------------------------------
  // Touch fallback: 1 finger orbit, 2 fingers pan + pinch zoom
  // ---------------------------------------------------------------------------

  void _onTouchDown(PointerDownEvent event, Offset local) {
    if (_gizmoPointer != null) return;
    _touches[event.pointer] = local;
    if (_touches.length == 1) {
      if (_tryStartGizmoDrag(event.pointer, local)) return;
      _touchOrbitPointer = event.pointer;
      _lastTouchOrbitPos = local;
    } else if (_touches.length == 2) {
      _touchOrbitPointer = null;
      _lastTouchOrbitPos = null;
      _resetTwoFingerBaseline();
    }
  }

  void _onTouchMove(int pointer, Offset local) {
    if (!_touches.containsKey(pointer)) return;
    _touches[pointer] = local;
    if (_gizmoPointer == pointer) {
      _applyGizmoDrag(local);
      return;
    }
    if (_touches.length >= 2) {
      final points = _touches.values.take(2).toList();
      final focal = (points[0] + points[1]) / 2;
      final distance = (points[0] - points[1]).distance;
      final lastFocal = _lastTwoFingerFocal;
      final lastDistance = _lastTwoFingerDistance;
      if (lastFocal != null) {
        widget.controller.panBy(
          focal.dx - lastFocal.dx,
          focal.dy - lastFocal.dy,
        );
      }
      if (lastDistance != null && lastDistance > 1e-3 && distance > 1e-3) {
        final scale = distance / lastDistance;
        if (scale != 1.0) widget.controller.zoomBy(-math.log(scale) * 300);
      }
      _lastTwoFingerFocal = focal;
      _lastTwoFingerDistance = distance;
    } else if (_touchOrbitPointer == pointer && _lastTouchOrbitPos != null) {
      final delta = local - _lastTouchOrbitPos!;
      _orbitByPixels(delta);
      _lastTouchOrbitPos = local;
    }
  }

  void _onTouchUp(int pointer, Offset local) {
    _touches.remove(pointer);
    if (_gizmoPointer == pointer) {
      _endGizmoDrag();
      return;
    }
    if (_touchOrbitPointer == pointer) {
      _touchOrbitPointer = null;
      _lastTouchOrbitPos = null;
    }
    if (_touches.length == 1) {
      final remaining = _touches.entries.first;
      _touchOrbitPointer = remaining.key;
      _lastTouchOrbitPos = remaining.value;
      _lastTwoFingerFocal = null;
      _lastTwoFingerDistance = null;
    } else if (_touches.isEmpty) {
      _lastTwoFingerFocal = null;
      _lastTwoFingerDistance = null;
    } else {
      _resetTwoFingerBaseline();
    }
  }

  void _resetTwoFingerBaseline() {
    if (_touches.length < 2) {
      _lastTwoFingerFocal = null;
      _lastTwoFingerDistance = null;
      return;
    }
    final points = _touches.values.take(2).toList();
    _lastTwoFingerFocal = (points[0] + points[1]) / 2;
    _lastTwoFingerDistance = (points[0] - points[1]).distance;
  }

  // ---------------------------------------------------------------------------
  // Hover, wheel, focus, keys
  // ---------------------------------------------------------------------------

  void _onPointerHover(PointerHoverEvent event) {
    if (event.kind == PointerDeviceKind.touch) return;
    _updateHover(event.localPosition);
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (_gizmoPointer != null) return;
    final delta = (-event.scrollDelta.dy)
        .clamp(
          -ViewportCameraController.maxScrollStep,
          ViewportCameraController.maxScrollStep,
        )
        .toDouble();
    widget.controller.zoomBy(delta);
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final isDown = event is KeyDownEvent || event is KeyRepeatEvent;
    final isUp = event is KeyUpEvent;

    if (_lookPointer != null) {
      // RMB held: W/A/S/D/Q/E and Shift belong to fly mode.
      if (ViewportCameraController.isFlyKey(key)) {
        if (isDown) {
          widget.controller.setHeldKey(key, true);
        } else if (isUp) {
          widget.controller.setHeldKey(key, false);
        }
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final editor = widget.editor;
    if (key == LogicalKeyboardKey.keyW) {
      editor?.mode = GizmoMode.move;
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyE) {
      editor?.mode = GizmoMode.rotate;
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      editor?.mode = GizmoMode.scale;
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      widget.onFrame();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onFocusChange(bool hasFocus) {
    if (!hasFocus) _releaseAll();
  }

  void _releaseAll() {
    _gizmoPointer = null;
    _gizmoHandle = null;
    _gizmoDragMode = null;
    _gizmoPivotScreen = null;
    _lastGizmoPointer = null;
    _orbitPointer = null;
    _orbitOrigin = null;
    _lastOrbitPointer = null;
    _orbitMoved = false;
    _lookPointer = null;
    _lastLookPointer = null;
    _panPointer = null;
    _lastPanPointer = null;
    _zoomDragPointer = null;
    _lastZoomDragY = null;
    _touches.clear();
    _touchOrbitPointer = null;
    _lastTouchOrbitPos = null;
    _lastTwoFingerFocal = null;
    _lastTwoFingerDistance = null;
    widget.controller.releaseAll();
    if (mounted && (_active != null || _hover != null)) {
      setState(() {
        _active = null;
        _hover = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final editor = widget.editor;
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      onFocusChange: _onFocusChange,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        onPointerHover: _onPointerHover,
        onPointerSignal: _onPointerSignal,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (editor != null)
              GizmoOverlay(
                editor: editor,
                camera: widget.camera,
                viewportSize: widget.viewportSize,
                repaint: widget.repaint,
                hoverHandle: _hover,
                activeHandle: _active,
              ),
          ],
        ),
      ),
    );
  }
}
