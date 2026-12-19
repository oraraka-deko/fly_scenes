import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_scene/scene.dart';

/// One clip from a loaded model, with a label that is unique in the picker.
class ModelAnimationEntry {
  const ModelAnimationEntry({
    required this.label,
    required this.animation,
    this.source,
  });

  final String label;
  final Animation animation;
  final Node? source;
}

/// Builds picker labels from glTF animation names.
///
/// Empty names become `Animation 1`, `Animation 2`, … and a repeated name
/// gets a numeric suffix so every dropdown value is unique.
List<String> uniqueAnimationLabels(Iterable<String> names) {
  final used = <String>{};
  final labels = <String>[];
  var unnamed = 0;
  for (final raw in names) {
    var label = raw.trim();
    if (label.isEmpty) {
      unnamed++;
      label = 'Animation $unnamed';
    }
    var unique = label;
    var suffix = 2;
    while (!used.add(unique)) {
      unique = '$label ($suffix)';
      suffix++;
    }
    labels.add(unique);
  }
  return labels;
}

/// Every animation on [model], in file order, paired with a unique label.
List<ModelAnimationEntry> listModelAnimations(Node model) {
  final animations = model.parsedAnimations;
  final labels = uniqueAnimationLabels(
    animations.map((animation) => animation.name),
  );
  return [
    for (var i = 0; i < animations.length; i++)
      ModelAnimationEntry(
        label: labels[i],
        animation: animations[i],
        source: model,
      ),
  ];
}

/// Animations available to [node], including clips on an animated ancestor
/// and clips on descendants when [node] is an import wrapper.
List<ModelAnimationEntry> listModelAnimationsForNode(Node node) {
  Node? current = node;
  while (current != null) {
    if (current.parsedAnimations.isNotEmpty) {
      return _listAnimations(current, current.parsedAnimations);
    }
    current = current.parent;
  }

  final sources = <Node>[];
  void walk(Node current) {
    if (current.parsedAnimations.isNotEmpty) sources.add(current);
    for (final child in current.children) {
      walk(child);
    }
  }

  walk(node);
  final animations = <(Node, Animation)>[
    for (final source in sources)
      for (final animation in source.parsedAnimations) (source, animation),
  ];
  final labels = uniqueAnimationLabels(
    animations.map((entry) => entry.$2.name),
  );
  return [
    for (var i = 0; i < animations.length; i++)
      ModelAnimationEntry(
        label: labels[i],
        animation: animations[i].$2,
        source: animations[i].$1,
      ),
  ];
}

List<ModelAnimationEntry> _listAnimations(
  Node source,
  List<Animation> animations,
) {
  final labels = uniqueAnimationLabels(
    animations.map((animation) => animation.name),
  );
  return [
    for (var i = 0; i < animations.length; i++)
      ModelAnimationEntry(
        label: labels[i],
        animation: animations[i],
        source: source,
      ),
  ];
}

/// `Idle` when the file has one, otherwise the first clip.
ModelAnimationEntry? preferredAnimation(List<ModelAnimationEntry> entries) {
  for (final entry in entries) {
    if (entry.label.toLowerCase() == 'idle') return entry;
  }
  if (entries.isEmpty) return null;
  return entries.first;
}

/// Resolves a glTF buffer or image URI against the `.gltf` file's directory.
///
/// `data:` URIs are handled by the importer and never reach here. `http` and
/// `https` URIs are rejected; sibling files on disk are the supported case.
String resolveGltfResourcePath(String gltfPath, String uri) {
  final reference = uri.trim();
  if (reference.isEmpty) {
    throw FormatException('glTF resource URI is empty');
  }
  final parsed = Uri.parse(reference);
  if (parsed.hasScheme && parsed.scheme != 'file') {
    throw FormatException(
      'glTF resource "$reference" is not a file next to the model',
    );
  }
  if (parsed.scheme == 'file') return parsed.toFilePath();
  final base = File(gltfPath).parent.uri;
  return base.resolve(reference).toFilePath();
}

/// Loads a `.glb` or `.gltf` from a filesystem path.
///
/// This uses the runtime importer ([Node.fromGlbBytes] / [Node.fromGltfBytes]),
/// so the file does not have to be a Flutter asset. A `.gltf` pulls its
/// buffers and images from the same folder (or a relative path beside it).
///
/// The returned node is the importer root. Parent it; do not replace its
/// transform. The runtime importer stores a handedness flip there.
Future<Node> loadModelFromPath(String path) async {
  final ext = _extension(path);
  if (ext != '.glb' && ext != '.gltf') {
    throw FormatException('Choose a .glb or .gltf file');
  }
  final bytes = await File(path).readAsBytes();
  if (ext == '.glb') return Node.fromGlbBytes(bytes);
  return Node.fromGltfBytes(
    bytes,
    resolveUri: (uri) => _readResource(path, uri),
  );
}

Future<Uint8List> _readResource(String gltfPath, String uri) {
  return File(resolveGltfResourcePath(gltfPath, uri)).readAsBytes();
}

String _extension(String path) {
  final normalized = path.replaceAll('\\', '/');
  final slash = normalized.lastIndexOf('/');
  final name = slash >= 0 ? normalized.substring(slash + 1) : normalized;
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return '';
  return name.substring(dot).toLowerCase();
}
