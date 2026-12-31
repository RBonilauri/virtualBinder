import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/shelf.dart';

void main() {
  test('un classeur plus rempli est plus large, dans des limites', () {
    expect(spineWidth(0), 58);
    expect(spineWidth(20), lessThan(spineWidth(100)));
    expect(spineWidth(100), lessThan(spineWidth(355)));
    expect(spineWidth(5000), 140);
    expect(spineWidth(100, scale: 1.3), closeTo(spineWidth(100) * 1.3, .001));
  });

  test('chaque rangée pleine prend toute la largeur', () {
    final rows = packShelves([100, 80, 90, 70, 120, 60], 360);
    for (final row in rows.take(rows.length - 1)) {
      final total = row.widths.fold<double>(0, (a, b) => a + b) + 6 * (row.widths.length - 1);
      expect(total, closeTo(360, .001));
    }
    expect([for (final r in rows) ...r.indexes], [0, 1, 2, 3, 4, 5]);
  });

  test('les proportions entre classeurs d’une rangée sont gardées', () {
    final row = packShelves([100, 50], 400, maxStretch: 10).single;
    expect(row.widths[0] / row.widths[1], closeTo(2, .001));
  });

  test('une rangée peu remplie ne grossit pas de façon ridicule', () {
    final row = packShelves([60], 360).single;
    expect(row.widths.single, closeTo(60 * 1.45, .001));
  });

  test('un classeur plus large que l’étagère tient seul sur sa rangée', () {
    final rows = packShelves([400, 60], 360);
    expect(rows.map((r) => r.indexes), [
      [0],
      [1],
    ]);
  });
}
