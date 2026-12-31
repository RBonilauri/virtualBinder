import 'package:virtualbinder/domain/text.dart';

/// Rang d'une rareté, de 0 (sans rareté) à 9 (les plus rares), pour trier par rareté.
/// Lit les noms du catalogue en français, anglais ou japonais (« Peu Commune »,
/// « Special illustration rare »…) et les codes du tableur (C, U, R, HR, SIR…).
/// Une rareté inconnue se range au milieu, avec les promos.
int rarityRank(String rarity) {
  final r = fold(rarity);
  if (r.isEmpty || r == 'none' || r.contains('sans rarete')) return 0;
  final code = r.replaceAll(' ', '');
  const codes = {
    'c': 1,
    'u': 2,
    'r': 4,
    'p': 3,
    'pr': 3,
    'hr': 5,
    'rad': 5,
    'ur': 6,
    'tr': 6,
    'ar': 7,
    'ir': 7,
    'chr': 7,
    'sr': 8,
    'sir': 8,
    'mr': 9,
  };
  if (codes[code] case final rank?) return rank;
  bool any(List<String> words) => words.any(r.contains);
  if (any(['mega hyper', 'hyper', 'couronne', 'crown', 'trois etoiles', 'three star', 'gold'])) return 9;
  if (any(['special illustration', 'illustration speciale', 'secret', 'deux etoiles', 'two star', 'super rare'])) {
    return 8;
  }
  if (any(['illustration', 'full art', 'chromatique ultra', 'shiny ultra', 'une etoile', 'one star', 'character'])) {
    return 7;
  }
  if (any([
    'ultra',
    'double',
    'triple',
    'vmax',
    'vstar',
    'shiny',
    'chromatique',
    'radi',
    'amazing',
    'magnifique',
    'ace spec',
    'high tech',
    'quatre diamants',
    'four diamond',
  ])) {
    return 6;
  }
  if (any(['holo', 'prime', 'legend', 'lv x', 'rare v', 'trois diamants', 'three diamond'])) return 5;
  if (any(['peu commune', 'uncommon', 'deux diamants', 'two diamond'])) return 2;
  if (any(['commune', 'common', 'un diamant', 'one diamond'])) return 1;
  if (r.contains('rare')) return 4;
  return 3;
}
