import 'package:flutter/foundation.dart';
import 'package:flutter_scene/scene.dart';

/// Owns animation playback state (active clip, speed, paused) so that the
/// speed and play/pause state survive switching between animation clips.
class AnimationPlaybackController extends ChangeNotifier {
  static const double minSpeed = 0.1;
  static const double maxSpeed = 3.0;
  static const double defaultSpeed = 1.0;

  AnimationClip? _clip;
  double _speed = defaultSpeed;
  bool _paused = false;
  bool _loop = true;

  /// The clip currently owned by this controller, if any.
  AnimationClip? get clip => _clip;

  /// Playback speed multiplier, clamped to [minSpeed]..[maxSpeed].
  double get speed => _speed;

  /// Whether playback is paused. Preserved across clip swaps.
  bool get paused => _paused;

  /// Stops the active clip and drops it. No-op when nothing is playing.
  void clearClip() {
    final clip = _clip;
    if (clip == null) return;
    clip.stop();
    _clip = null;
    notifyListeners();
  }

  /// Replaces the active clip. The previous clip is stopped, the new clip is
  /// reset to t = 0, receives the current speed and play/pause state, and is
  /// started unless paused.
  void attachClip(AnimationClip clip, {required bool loop}) {
    _clip?.stop();
    _loop = loop;
    _clip = clip;
    clip
      ..loop = loop
      ..playbackTimeScale = _speed
      ..seek(0);
    if (_paused) {
      clip.pause();
    } else {
      clip.play();
    }
    notifyListeners();
  }

  /// Updates the playback speed (clamped to [minSpeed]..[maxSpeed]) and applies
  /// it to the active clip.
  void setSpeed(double value) {
    final clamped = value.clamp(minSpeed, maxSpeed).toDouble();
    if (clamped == _speed) return;
    _speed = clamped;
    _clip?.playbackTimeScale = clamped;
    notifyListeners();
  }

  /// Toggles between playing and paused, updating the active clip.
  void togglePause() {
    _paused = !_paused;
    final clip = _clip;
    if (clip != null) {
      if (_paused) {
        clip.pause();
      } else {
        clip.play();
      }
    }
    notifyListeners();
  }

  /// Stops the active clip at its first frame and leaves it paused.
  void stop() {
    _paused = true;
    _clip?.stop();
    notifyListeners();
  }

  /// Whether the next attached clip should loop. Defaults to true.
  bool get loop => _loop;
}
