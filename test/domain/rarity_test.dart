import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/rarity.dart';

void main() {
  test('les raretés se rangent dans le bon ordre, en toutes langues', () {
    final ordered = [
      ['Sans Rareté', 'None', '', '-'],
      ['Commune', 'Common', 'C', 'Un Diamant'],
      ['Peu Commune', 'Uncommon', 'U'],
      ['Promo', 'P'],
      ['Rare', 'R'],
      ['Holo Rare', 'Rare Holo', 'Rare Prime', 'LÉGENDE', 'HR'],
      ['Double rare', 'Ultra Rare', 'Holo Rare VMAX', 'Shiny rare', 'Radieux Rare', 'ACE SPEC Rare', 'UR'],
      ['Illustration rare', 'Dresseur Full Art', 'Character Rare', 'IR'],
      ['Illustration spéciale rare', 'Special illustration rare', 'Secret Rare', 'SIR'],
      ['Hyper rare', 'Méga Hyper Rare', 'Couronne', 'MR'],
    ];
    for (final (index, group) in ordered.indexed) {
      for (final name in group) {
        expect(rarityRank(name), index, reason: name);
      }
    }
  });
}
