import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fly_scenes/controllers/animation_playback_controller.dart';

AnimationClip _makeClip(Node bindTarget, String name) =>
    AnimationClip(Animation(name: name), bindTarget);

void main() {
  group('AnimationPlaybackController', () {
    late AnimationPlaybackController controller;
    late Node bindTarget;

    setUp(() {
      controller = AnimationPlaybackController();
      bindTarget = Node(name: 'root');
    });

    tearDown(() {
      controller.dispose();
    });

    test('default state', () {
      expect(controller.speed, 1.0);
      expect(controller.paused, isFalse);
      expect(controller.clip, isNull);
    });

    test('setSpeed clamps to 0.1..3.0 and applies to active clip', () {
      final clip = _makeClip(bindTarget, 'a');
      controller.attachClip(clip, loop: true);

      controller.setSpeed(99);
      expect(controller.speed, 3.0);
      expect(clip.playbackTimeScale, 3.0);

      controller.setSpeed(-5);
      expect(controller.speed, 0.1);
      expect(clip.playbackTimeScale, 0.1);

      controller.setSpeed(1.5);
      expect(controller.speed, 1.5);
      expect(clip.playbackTimeScale, 1.5);
    });

    test('attachClip sets loop, speed, start time and play state', () {
      controller.setSpeed(2.0);
      final clip = _makeClip(bindTarget, 'a');
      controller.attachClip(clip, loop: true);

      expect(controller.clip, same(clip));
      expect(clip.loop, isTrue);
      expect(clip.playbackTimeScale, 2.0);
      expect(clip.playing, isTrue);
      expect(clip.playbackTime, 0);
    });

    test('togglePause pauses and resumes clip', () {
      final clip = _makeClip(bindTarget, 'a');
      controller.attachClip(clip, loop: true);
      expect(clip.playing, isTrue);

      controller.togglePause();
      expect(controller.paused, isTrue);
      expect(clip.playing, isFalse);

      controller.togglePause();
      expect(controller.paused, isFalse);
      expect(clip.playing, isTrue);
    });

    test('speed and paused state survive switching animations', () {
      final first = _makeClip(bindTarget, 'a');
      controller.attachClip(first, loop: true);
      controller.setSpeed(0.25);
      controller.togglePause();

      final second = _makeClip(bindTarget, 'b');
      controller.attachClip(second, loop: true);

      expect(second.playbackTimeScale, 0.25);
      expect(second.playing, isFalse);
      expect(controller.speed, 0.25);
      expect(controller.paused, isTrue);
    });

    test(
      'switching clips stops the previous clip and starts the new at t=0',
      () {
        final first = _makeClip(bindTarget, 'a');
        controller.attachClip(first, loop: true);
        expect(first.playing, isTrue);

        final second = _makeClip(bindTarget, 'b');
        controller.attachClip(second, loop: false);

        expect(first.playing, isFalse);
        expect(first.playbackTime, 0);
        expect(second.playing, isTrue);
        expect(second.playbackTime, 0);
        expect(second.loop, isFalse);
      },
    );

    test('clearClip stops playback and drops the clip', () {
      final clip = _makeClip(bindTarget, 'a');
      controller.attachClip(clip, loop: true);
      controller.clearClip();
      expect(clip.playing, isFalse);
      expect(controller.clip, isNull);
      controller.clearClip();
      expect(controller.clip, isNull);
    });

    test('notifies listeners on speed and pause changes', () {
      var notifications = 0;
      controller.addListener(() => notifications++);
      controller.setSpeed(2);
      controller.togglePause();
      expect(notifications, 2);
    });
  });
}
