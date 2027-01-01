import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/catalog.dart';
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

  test('un nom exact passe avant les noms qui commencent pareil', () {
    final catalog = Catalog([
      LangCatalog.fromJson({
        'lang': 'fr',
        'sets': [
          ['bw1', 'Noir & Blanc', 'bw', 'Noir & Blanc', '2011-04-25'],
          ['30th-c', 'Collection Classique 30e Anniversaire', 'me', 'Méga-Évolution', '2026-09-16'],
        ],
        'illustrators': <String>[],
        'rarities': <String>[],
        'cards': [
          for (var i = 1; i <= 150; i++) [0, '$i', 'Noctali $i', -1, -1, 0],
          [1, '021', 'N', -1, -1, 0],
          [1, '022', 'Nostenfert G', -1, -1, 0],
        ],
      }),
    ]);
    expect(catalog.search('n').first.name, 'N');
    expect(catalog.search('n 30').first.name, 'N');
  });

  test('date de sortie d’une carte : celle de son extension', () {
    expect(smallCatalog.releasedOf('fr:xy11-50'), DateTime(2016, 8, 3));
    expect(smallCatalog.releasedOf('fr:inconnue-1'), isNull);
    expect(smallCatalog.releasedOf(null), isNull);
  });

  test('numéros dans l’ordre humain', () {
    final numbers = ['150', '56', 'SM10', '9', 'SM9', '055']..sort(compareNumbers);
    expect(numbers, ['9', '055', '56', '150', 'SM9', 'SM10']);
  });

  test('un classeur se range par date, puis numéro, puis version', () {
    Item card(String id, String key, {String variant = ''}) =>
        Item(id: id, personId: 'moi', name: 'x', catalogId: key, variant: variant);
    final items = [
      const Item(id: 'h', personId: 'moi', name: 'Hors catalogue'),
      const Item(id: 'v', personId: 'moi', name: 'Pas reconnue', setName: 'Offensive Vapeur', number: '52'),
      card('r', 'fr:xy11-50', variant: 'Reverse'),
      card('b', 'fr:xy11-51'),
      card('a', 'fr:xy11-50'),
      card('p', 'fr:xyp-XY187'),
    ]..sort(smallCatalog.byRelease);
    expect(items.map((i) => i.id), ['p', 'a', 'r', 'b', 'v', 'h']);
  });

  test('numéro tel qu’imprimé sur la carte', () {
    const set = CatalogSet(id: 'xy11', name: 'Offensive Vapeur', serieId: 'xy', serie: 'XY', official: 114);
    const card = CatalogCard(lang: 'fr', id: 'xy11-50', name: 'Lugulabre', number: '50', set: set);
    expect(numberLabel(const Item(id: '1', personId: 'm', name: 'x', number: '50'), card), '50/114');
    expect(numberLabel(const Item(id: '1', personId: 'm', name: 'x', number: 'XY187'), card), 'XY187');
    expect(numberLabel(const Item(id: '1', personId: 'm', name: 'x', number: '50'), null), '50');
    expect(numberLabel(const Item(id: '1', personId: 'm', name: 'x', ref: 'STS 50'), null), 'STS 50');
  });

  test('tri par numéro de Pokédex : carte reliée, sinon même nom ; dresseurs à la fin', () {
    const boss = Item(id: 'b', personId: 'moi', name: 'Ordre du Boss');
    const lugulabre = Item(id: 'l', personId: 'moi', name: 'Lugulabre', catalogId: 'fr:xy11-50');
    const lamperoie = Item(id: 'p', personId: 'moi', name: 'Lampéroie');
    const celebi = Item(id: 'c', personId: 'moi', name: 'Celebi', catalogId: 'fr:xyp-XY187');
    final sorted = [boss, lugulabre, lamperoie, celebi]..sort(smallCatalog.byDex);
    expect([for (final i in sorted) i.name], ['Celebi', 'Lampéroie', 'Lugulabre', 'Ordre du Boss']);
    expect(smallCatalog.card('en:xy11-50')?.dex, isNull);
  });
}
