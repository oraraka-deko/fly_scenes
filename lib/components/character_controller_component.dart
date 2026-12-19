import 'dart:math' as math;

import 'package:flutter_scene/kit.dart' show ThirdPersonControllerComponent;
import 'package:flutter_scene/scene.dart' show AnimationClip, Component, Node;
import 'package:flutter_scene_input/flutter_scene_input.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../model_file_loader.dart';

class CharacterControllerComponent extends ThirdPersonControllerComponent {
  CharacterControllerComponent({
    super.walkSpeed = 4,
    double runSpeed = 7,
    super.jumpVelocity = 5.5,
    super.groundPlaneHeight,
    super.footOffset = 0,
    super.turnSpeed = 12,
    super.rotatesToMovement = true,
    super.gravity = 18,
    super.maxSlopeAngleDegrees = 45,
    super.coyoteTimeWindow = 0.12,
    super.jumpBufferWindow = 0.15,
    super.landingJumpDelay = 0.20,
    super.groundLayerMask = 0xFFFFFFFF,
    super.obstacleRadius = 0.85,
    super.obstacleHeight = 1.8,
  }) : _runSpeed = runSpeed {
    runMultiplier = runSpeed / walkSpeed.clamp(0.1, double.infinity);
  }

  bool enableJump = true;
  bool enableRunning = true;
  bool runtimeActive = false;
  String? idleAnimation;
  String? walkAnimation;
  String? runAnimation;
  String? jumpAnimation;

  double _runSpeed;

  double _animationPlaybackSpeed = 1;
  double get animationPlaybackSpeed => _animationPlaybackSpeed;
  set animationPlaybackSpeed(double value) {
    _animationPlaybackSpeed = value.clamp(0.1, 3.0).toDouble();
  }

  double get runSpeed => _runSpeed;
  set runSpeed(double value) {
    _runSpeed = value.clamp(0.1, 20.0).toDouble();
    runMultiplier = _runSpeed / walkSpeed.clamp(0.1, double.infinity);
  }

  bool get drivesAnimations =>
      idleAnimation != null ||
      walkAnimation != null ||
      (enableRunning && runAnimation != null) ||
      (enableJump && jumpAnimation != null);

  List<ModelAnimationEntry> get animationOptions =>
      isAttached ? listModelAnimationsForNode(node) : const [];

  List<ModelAnimationEntry> _runtimeAnimationOptions = const [];
  AnimationClip? _activeClip;
  Node? _activeClipNode;
  String? _activeAnimation;

  @override
  void onAttach() {
    _runtimeAnimationOptions = listModelAnimationsForNode(node);
  }

  @override
  void update(double deltaSeconds) {
    if (!runtimeActive) return;
    final player = node.playerInput;
    final movement = player?.vector(DefaultActions.move) ?? vm.Vector2.zero();
    final running =
        enableRunning &&
        (player?.button(DefaultActions.sprint).pressed ?? false);
    runMultiplier = runSpeed / walkSpeed.clamp(0.1, double.infinity);
    setMoveInput(
      movement,
      isRunning: running,
      cameraHeadingYaw: _movementHeadingYaw(),
    );
    if (enableJump &&
        (player?.button(DefaultActions.jump).justPressed ?? false)) {
      jump();
    }

    super.update(deltaSeconds);
    _updateAnimation(movement, running);
  }

  @override
  void onDetach() {
    _stopActiveAnimation();
  }

  void stopAnimation() => _stopActiveAnimation();

  void setRuntimeActive(bool active) {
    if (runtimeActive == active) return;
    runtimeActive = active;
    if (!active) {
      setMoveInput(vm.Vector2.zero());
      velocity = vm.Vector3.zero();
      isGrounded = false;
      stopAnimation();
    }
  }

  @override
  Component? cloneFor(Node cloneOwner) =>
      CharacterControllerComponent(
          walkSpeed: walkSpeed,
          runSpeed: runSpeed,
          jumpVelocity: jumpVelocity,
          groundPlaneHeight: groundPlaneHeight,
          footOffset: footOffset,
          turnSpeed: turnSpeed,
          rotatesToMovement: rotatesToMovement,
          gravity: gravity,
          maxSlopeAngleDegrees: maxSlopeAngleDegrees,
          coyoteTimeWindow: coyoteTimeWindow,
          jumpBufferWindow: jumpBufferWindow,
          landingJumpDelay: landingJumpDelay,
          groundLayerMask: groundLayerMask,
          obstacleRadius: obstacleRadius,
          obstacleHeight: obstacleHeight,
        )
        ..enableJump = enableJump
        ..enableRunning = enableRunning
        ..runtimeActive = runtimeActive
        ..idleAnimation = idleAnimation
        ..walkAnimation = walkAnimation
        ..runAnimation = runAnimation
        ..jumpAnimation = jumpAnimation
        ..animationPlaybackSpeed = animationPlaybackSpeed;

  void _updateAnimation(vm.Vector2 movement, bool running) {
    if (!drivesAnimations) {
      _stopActiveAnimation();
      return;
    }

    String? selected;
    if (!isGrounded && enableJump) {
      selected = jumpAnimation;
    } else if (movement.length2 > 0.0001) {
      selected = running ? runAnimation ?? walkAnimation : walkAnimation;
    } else {
      selected = idleAnimation;
    }
    if (selected == null) {
      _stopActiveAnimation();
      return;
    }

    if (_activeAnimation == selected && _activeClip != null) {
      _activeClip!.playbackTimeScale = animationPlaybackSpeed;
      return;
    }

    ModelAnimationEntry? entry;
    for (final option in _runtimeAnimationOptions) {
      if (option.label == selected) {
        entry = option;
        break;
      }
    }
    final source = entry?.source;
    if (entry == null || source == null) {
      _stopActiveAnimation();
      return;
    }
    _stopActiveAnimation();
    final clip = source.createAnimationClip(entry.animation)
      ..loop = selected != jumpAnimation
      ..playbackTimeScale = animationPlaybackSpeed
      ..play();
    _activeClip = clip;
    _activeClipNode = source;
    _activeAnimation = selected;
  }

  void _stopActiveAnimation() {
    final clip = _activeClip;
    if (clip == null) return;
    clip.stop();
    _activeClipNode?.removeAnimationClip(clip);
    _activeClip = null;
    _activeClipNode = null;
    _activeAnimation = null;
  }

  double _movementHeadingYaw() {
    final forward = node.forward;
    if (forward.x * forward.x + forward.z * forward.z < 1e-12) {
      return yaw;
    }
    return math.atan2(-forward.x, -forward.z);
  }
}
