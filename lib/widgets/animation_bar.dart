import 'package:material_ui/material_ui.dart';

import '../controllers/animation_playback_controller.dart';

class AnimationExplorer extends StatelessWidget {
  const AnimationExplorer({
    super.key,
    required this.controller,
    required this.animationNames,
    required this.selectedAnimation,
    required this.onAnimationSelected,
    this.embedded = false,
  });

  final AnimationPlaybackController controller;
  final List<String> animationNames;
  final String? selectedAnimation;
  final ValueChanged<String> onAnimationSelected;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final contents = Padding(
      padding: const EdgeInsets.all(8),
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final paused = controller.paused;
          return Column(
            children: [
              Expanded(
                child: ListView.builder(
                  key: const ValueKey('animation-list'),
                  itemCount: animationNames.length,
                  itemBuilder: (context, index) {
                    final name = animationNames[index];
                    final selected = name == selectedAnimation;
                    return ListTile(
                      key: ValueKey('animation-item-$name'),
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      selected: selected,
                      leading: Icon(
                        selected ? Icons.play_arrow : Icons.animation,
                        size: 18,
                      ),
                      title: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => onAnimationSelected(name),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              Row(
                children: [
                  IconButton(
                    key: const ValueKey('animation-play-pause'),
                    tooltip: paused ? 'Play' : 'Pause',
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                    onPressed: controller.togglePause,
                  ),
                  IconButton(
                    key: const ValueKey('animation-stop'),
                    tooltip: 'Stop and rewind',
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.stop),
                    onPressed: controller.stop,
                  ),
                  Expanded(
                    child: Slider(
                      key: const ValueKey('animation-speed-slider'),
                      min: AnimationPlaybackController.minSpeed,
                      max: AnimationPlaybackController.maxSpeed,
                      value: controller.speed,
                      onChanged: controller.setSpeed,
                    ),
                  ),
                  SizedBox(
                    width: 42,
                    child: Text(
                      '${controller.speed.toStringAsFixed(1)}×',
                      key: const ValueKey('animation-speed-label'),
                      textAlign: TextAlign.right,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('animation-speed-reset'),
                    tooltip: 'Reset speed to 1.0×',
                    constraints: const BoxConstraints.tightFor(
                      width: 40,
                      height: 40,
                    ),
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.restart_alt, size: 18),
                    onPressed: () => controller.setSpeed(
                      AnimationPlaybackController.defaultSpeed,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    if (embedded) return contents;
    return Card(
      elevation: 6,
      child: SizedBox(width: 312, height: 340, child: contents),
    );
  }
}
