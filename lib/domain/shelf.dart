import 'dart:math' as math;

/// Largeur naturelle d'une tranche de classeur, en points, selon son nombre de cartes :
/// elle grandit comme la racine carrée, pour qu'un gros classeur soit plus large qu'un petit
/// sans écraser les autres. Entre 64 (vide) et 77 (environ 350 cartes et plus) : au plus
/// 1,2 fois la plus petite, choix de Pickles.
double spineWidth(int cards, {double scale = 1}) => (60 + .9 * math.sqrt(cards)).clamp(64.0, 77.0) * scale;

/// Une rangée d'étagère : les classeurs qu'elle porte et la largeur donnée à chacun.
typedef ShelfRow = ({List<int> indexes, List<double> widths});

/// Range les tranches de largeurs [natural] sur des étagères de [available] points, dans
/// l'ordre, en remplissant chaque rangée. Une rangée s'étire pour prendre toute la largeur :
/// la place libre est partagée à parts égales, pour que les gros classeurs ne gonflent pas
/// plus que les petits. Chaque tranche gagne au plus ([maxStretch] - 1) fois la largeur
/// moyenne de sa rangée : la dernière, souvent peu remplie, garde alors un vide à droite
/// plutôt que des classeurs démesurés.
List<ShelfRow> packShelves(List<double> natural, double available, {double gap = 6, double maxStretch = 1.45}) {
  final rows = <ShelfRow>[];
  var start = 0;
  while (start < natural.length) {
    var end = start;
    var used = 0.0;
    while (end < natural.length) {
      final next = used + (end > start ? gap : 0) + natural[end];
      if (next > available && end > start) break;
      used = next;
      end++;
    }
    final widths = natural.sublist(start, end);
    final gaps = gap * (widths.length - 1);
    final sum = widths.fold<double>(0, (a, b) => a + b);
    final extra = math.min((available - gaps - sum) / widths.length, (maxStretch - 1) * sum / widths.length);
    rows.add((
      indexes: [for (var i = start; i < end; i++) i],
      widths: [for (final w in widths) w + math.max(0, extra)],
    ));
    start = end;
  }
  return rows;
}
