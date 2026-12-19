import 'package:flutter_scene/scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly_scenes/character_material_fix.dart';

void main() {
  test('opaque parts ignore alpha and stay single sided', () {
    for (final name in ['MII_Pl01001_face_GPA_TM', 'MII_Pl01001_mask']) {
      final correction = correctionForMaterialName(name);
      expect(correction.alphaMode, AlphaMode.opaque);
      expect(correction.doubleSided, isFalse);
    }
  });

  test('hair and hood are cutouts drawn from both sides', () {
    for (final name in ['MII_Pl01001_hair', 'MII_Pl01001_hood_hideC']) {
      final correction = correctionForMaterialName(name);
      expect(correction.alphaMode, AlphaMode.mask);
      expect(correction.doubleSided, isTrue);
    }
  });

  test('body and arm hide masks are single-sided cutouts', () {
    for (final name in [
      'MII_Pl01001_body_GPA_TM',
      'MII_Pl01001_Lhand_GPB_hideB_TM',
      'MII_Pl01001_RarmbreakA_GPA_ShideA_TM',
      'MII_Pl01001_eye_GPD',
    ]) {
      final correction = correctionForMaterialName(name);
      expect(correction.alphaMode, AlphaMode.mask);
      expect(correction.doubleSided, isFalse);
    }
  });
}
