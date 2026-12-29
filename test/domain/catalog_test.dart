import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/library.dart';

import '../features/harness.dart';

Item line(String name, String set, String number, [String language = 'FR']) =>
    Item(id: '1', personId: 'moi', name: name, setName: set, number: number, language: language);

void main() {
  String? key(Item item) => smallCatalog.match(item)?.key;

  test('retrouve la carte dans sa langue', () {
    expect(key(line('Lugulabre', 'XY Offensive Vapeur', '050')), 'fr:xy11-50');
    expect(key(line('Chandelure', 'XY Offensive Vapeur', '50', 'EN')), 'en:xy11-50');
  });

  test('une carte japonaise décrite en français garde l’image française', () {
    expect(key(line('Lugulabre', 'XY Offensive Vapeur', '50', 'JP')), 'fr:xy11-50');
  });

  test('promo numérotée sans son préfixe', () {
    expect(key(line('Celebi', 'Promo XY', '187')), 'fr:xyp-XY187');
  });

  test('extension que TCGdex n’a qu’en anglais, nom traduit', () {
    expect(key(line('Lugulabre-EX', 'Noir & Blanc Trésors Légendaires', '77')), null);
    expect(key(line('Lugulabre', 'Noir & Blanc Trésors Légendaires', '77')), 'en:bw11-77');
    expect(key(line('Lugulabre', 'Noir & Blanc Trésors Légendaires', '78')), null);
  });

  test('dans le doute, rien', () {
    expect(key(line('Pikachu', 'XY Offensive Vapeur', '50')), null);
    expect(key(line('Lugulabre', 'Extension inconnue', '50')), null);
    expect(key(line('Lugulabre', 'XY Offensive Vapeur', '')), null);
  });

  test('image de l’autre langue quand elle manque', () {
    expect(smallCatalog.imageOf('fr:xy11-51'), 'https://assets.tcgdex.net/en/xy/xy11/51/low.webp');
    expect(smallCatalog.imageOf('fr:xy11-50', large: true), 'https://assets.tcgdex.net/fr/xy/xy11/50/high.webp');
    expect(smallCatalog.imageOf('fr:inconnue'), null);
  });

  test('recherche par nom, artiste et numéro', () {
    expect(smallCatalog.search('komiya 50').map((c) => c.key), ['fr:xy11-50']);
    expect(smallCatalog.search('lamperoie').single.name, 'Lampéroie');
    expect(smallCatalog.search('  '), isEmpty);
  });

  test('date de sortie d’une carte : celle de son extension', () {
    expect(smallCatalog.releasedOf('fr:xy11-50'), DateTime(2016, 8, 3));
    expect(smallCatalog.releasedOf('fr:inconnue-1'), isNull);
    expect(smallCatalog.releasedOf(null), isNull);
  });
}
