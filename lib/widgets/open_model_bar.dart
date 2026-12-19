import 'package:material_ui/material_ui.dart';

/// Top-left control for opening a `.glb` or `.gltf` from disk.
class OpenModelBar extends StatelessWidget {
  const OpenModelBar({
    super.key,
    required this.fileName,
    required this.animationCount,
    required this.busy,
    required this.onOpen,
    this.error,
  });

  final String fileName;
  final int animationCount;
  final bool busy;
  final VoidCallback? onOpen;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final countLabel = animationCount == 1
        ? '1 animation'
        : '$animationCount animations';
    return Card(
      elevation: 6,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  FilledButton.icon(
                    key: const ValueKey('open-model'),
                    onPressed: busy ? null : onOpen,
                    icon: busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.folder_open, size: 16),
                    label: const Text('Add model'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      countLabel,
                      key: const ValueKey('open-model-count'),
                      style: theme.textTheme.labelSmall,
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                fileName,
                key: const ValueKey('open-model-name'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
              if (error != null) ...[
                const SizedBox(height: 6),
                Text(
                  error!,
                  key: const ValueKey('open-model-error'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
