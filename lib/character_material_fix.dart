import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// How an imported character material should draw.
///
/// The Blender export marks every material `BLEND` and `doubleSided`. Blend
/// materials skip the depth pass, so overlapping skinned shells sort through
/// each other (holes, ghosted arms, the dark rings of a tube's far wall).
class CharacterMaterialCorrection {
  const CharacterMaterialCorrection({
    required this.alphaMode,
    required this.doubleSided,
  });

  final AlphaMode alphaMode;
  final bool doubleSided;
}

/// Classifies a glTF material name from `Character_All_Animations.glb`.
///
/// Face and the neck mask textures are fully opaque. Hair cards and the hood
/// sheet need both sides. Everything else is a hide-mask cutout: alpha-tested
/// and single-sided so the limb shells occlude themselves.
CharacterMaterialCorrection correctionForMaterialName(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('face') || lower.contains('_mask')) {
    return const CharacterMaterialCorrection(
      alphaMode: AlphaMode.opaque,
      doubleSided: false,
    );
  }
  final cards = lower.contains('hair') || lower.contains('hood');
  return CharacterMaterialCorrection(
    alphaMode: AlphaMode.mask,
    doubleSided: cards,
  );
}

const double _kAlphaCutoff = 0.5;
const double _kBoundsEpsilon = 1e-3;

/// Whether [root] is the Blender character export this fix was written for.
///
/// Other runtime-loaded models keep the materials the importer produced.
bool modelUsesCutoutCharacterMaterials(Node root) {
  var found = false;
  void visit(Node node) {
    if (found) return;
    final mesh = node.mesh;
    if (mesh != null) {
      for (final primitive in mesh.primitives) {
        final name = primitive.material.name.toLowerCase();
        if (name.contains('mii_pl') || name.contains('hide')) {
          found = true;
          return;
        }
      }
    }
    for (final child in node.children) {
      visit(child);
    }
  }

  visit(root);
  return found;
}

/// Rewrites materials on [root] and hides the exporter's duplicate shells.
///
/// Primitives 15 and 16 of the character mesh are byte-identical copies of
/// the hair and the hood. Drawn again as opaque they z-fight with the first
/// copy, so the second one is hidden.
void correctCharacterMaterials(Node root) {
  _visit(root);
}

void _visit(Node node) {
  final mesh = node.mesh;
  if (mesh != null) {
    final kept = <(String, vm.Aabb3?)>[];
    for (final primitive in mesh.primitives) {
      final material = primitive.material;
      if (material is! PhysicallyBasedMaterial) continue;
      final bounds = primitive.geometry.localBounds;
      if (_alreadyKept(kept, material.name, bounds)) {
        primitive.visible = false;
        continue;
      }
      kept.add((material.name, bounds));
      final correction = correctionForMaterialName(material.name);
      material.alphaMode = correction.alphaMode;
      material.doubleSided = correction.doubleSided;
      if (correction.alphaMode == AlphaMode.mask) {
        material.alphaCutoff = _kAlphaCutoff;
      }
    }
  }
  for (final child in node.children) {
    _visit(child);
  }
}

bool _alreadyKept(
  List<(String, vm.Aabb3?)> kept,
  String name,
  vm.Aabb3? bounds,
) {
  for (final entry in kept) {
    if (entry.$1 != name) continue;
    if (_sameBounds(entry.$2, bounds)) return true;
  }
  return false;
}

bool _sameBounds(vm.Aabb3? a, vm.Aabb3? b) {
  if (identical(a, b)) return true;
  if (a == null || b == null) return false;
  return (a.min.x - b.min.x).abs() < _kBoundsEpsilon &&
      (a.min.y - b.min.y).abs() < _kBoundsEpsilon &&
      (a.min.z - b.min.z).abs() < _kBoundsEpsilon &&
      (a.max.x - b.max.x).abs() < _kBoundsEpsilon &&
      (a.max.y - b.max.y).abs() < _kBoundsEpsilon &&
      (a.max.z - b.max.z).abs() < _kBoundsEpsilon;
}
