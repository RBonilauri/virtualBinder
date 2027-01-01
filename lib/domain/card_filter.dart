import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/rarity.dart';
import 'package:virtualbinder/domain/text.dart';

/// Les raretés telles que le filtre les propose, par rang de [rarityRank].
const rarityLabels = {
  0: 'Sans rareté',
  1: 'Commune',
  2: 'Peu commune',
  3: 'Promo et autres',
  4: 'Rare',
  5: 'Holo',
  6: 'Ultra rare',
  7: 'Illustration rare',
  8: 'Illustration spéciale, secrète',
  9: 'Hyper rare, gold',
};

/// Ce que le filtre sait d'une carte au-delà de la collection : sa rareté (catalogue, sinon
/// tableur), son illustrateur et sa valeur du jour.
typedef CardFacts = ({String rarity, String? illustrator, double? value});

/// Le filtre des classeurs et des onglets à plat. Vide, il garde tout ; chaque choix fait
/// s'ajoute aux autres, et plusieurs valeurs d'un même choix s'additionnent (Holo ou Rare).
class CardFilter {
  const new({
    this.text = '',
    this.rarities = const {},
    this.sets = const {},
    this.languages = const {},
    this.variants = const {},
    this.conditions = const {},
    this.origins = const {},
    this.minValue,
    this.maxValue,
    this.doubles = false,
  });

  /// Chaque mot au début d'un mot du nom, de l'extension, du numéro ou de l'illustrateur.
  final String text;
  final Set<int> rarities;
  final Set<String> sets;
  final Set<String> languages;
  final Set<String> variants;
  final Set<String> conditions;
  final Set<Origin> origins;

  /// Valeur du jour, en euros ; une carte sans valeur n'y répond pas.
  final double? minValue;
  final double? maxValue;

  /// Seulement les cartes en plusieurs exemplaires.
  final bool doubles;

  static const none = CardFilter();

  /// Le nombre de choix faits, pour le dire sur le bouton.
  int get count => [
    text.trim().isNotEmpty,
    rarities.isNotEmpty,
    sets.isNotEmpty,
    languages.isNotEmpty,
    variants.isNotEmpty,
    conditions.isNotEmpty,
    origins.isNotEmpty,
    minValue != null || maxValue != null,
    doubles,
  ].where((b) => b).length;

  bool get isEmpty => count == 0;

  bool matches(Item item, CardFacts facts) {
    if (rarities.isNotEmpty && !rarities.contains(rarityRank(facts.rarity))) return false;
    if (sets.isNotEmpty && !sets.contains(item.setName)) return false;
    if (languages.isNotEmpty && !languages.contains(item.language)) return false;
    if (variants.isNotEmpty && !variants.contains(item.variant)) return false;
    if (conditions.isNotEmpty && !conditions.contains(item.condition)) return false;
    if (origins.isNotEmpty && !origins.contains(item.origin)) return false;
    if (doubles && item.quantity < 2) return false;
    if (minValue != null || maxValue != null) {
      final value = facts.value;
      if (value == null) return false;
      if (minValue != null && value < minValue!) return false;
      if (maxValue != null && value > maxValue!) return false;
    }
    final words = fold(text).split(' ').where((w) => w.isNotEmpty);
    if (words.isNotEmpty) {
      final hay = ' ${fold([item.name, item.setName, item.number, facts.illustrator ?? ''].join(' '))} ';
      if (!words.every((w) => hay.contains(' $w'))) return false;
    }
    return true;
  }
}
