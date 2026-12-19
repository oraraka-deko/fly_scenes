import 'package:material_ui/material_ui.dart';

import '../controllers/animation_playback_controller.dart';

/// Bottom overlay bar with animation playback speed, play/pause, speed reset
/// and the animation picker.
class AnimationBar extends StatelessWidget {
  const AnimationBar({
    super.key,
    required this.controller,
    required this.animationNames,
    required this.selectedAnimation,
    required this.onAnimationSelected,
  });

  final AnimationPlaybackController controller;
  final List<String> animationNames;
  final String? selectedAnimation;
  final ValueChanged<String> onAnimationSelected;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final paused = controller.paused;
            return Row(
              children: [
                const Icon(Icons.directions_run, size: 20),
                const SizedBox(width: 4),
                IconButton(
                  key: const ValueKey('animation-play-pause'),
                  tooltip: paused ? 'Play' : 'Pause',
                  icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                  onPressed: controller.togglePause,
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 180,
                  child: Slider(
                    key: const ValueKey('animation-speed-slider'),
                    min: AnimationPlaybackController.minSpeed,
                    max: AnimationPlaybackController.maxSpeed,
                    value: controller.speed,
                    onChanged: controller.setSpeed,
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text(
                    '${controller.speed.toStringAsFixed(2)}×',
                    key: const ValueKey('animation-speed-label'),
                    textAlign: TextAlign.right,
                  ),
                ),
                IconButton(
                  key: const ValueKey('animation-speed-reset'),
                  tooltip: 'Reset speed to 1.0×',
                  icon: const Icon(Icons.restart_alt, size: 20),
                  onPressed: () =>
                      controller.setSpeed(AnimationPlaybackController.defaultSpeed),
                ),
                const SizedBox(width: 4),
                const SizedBox(
                  height: 28,
                  child: VerticalDivider(width: 16),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: DropdownButton<String>(
                    key: const ValueKey('animation-picker'),
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    value: selectedAnimation,
                    hint: const Text('No animation'),
                    items: animationNames
                        .map((n) => DropdownMenuItem(value: n, child: Text(n)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) onAnimationSelected(v);
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
