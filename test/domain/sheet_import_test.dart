import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/sheet_import.dart';

const importer = SheetImport(meId: 'moi', lId: 'l', yId: 'y');
const header = ['DESCRIPTION', 'LOC', 'REF', 'ETAT', 'RARETE', 'EXTRA', 'LANGUE', 'COMM', 'NUM', '', 'Date'];

ImportPreview read(List<List<String>> rows, {String name = 'KOMIYA'}) => importer.read([
  SheetTab(name, [header, ...rows]),
]);

void main() {
  test('une ligne possédée avec un prix', () {
    final p = read([
      ['Lugulabre (XY Offensive Vapeur 50)', 'R', 'STS 50', 'NM', 'HR', 'REVERSE', 'FR', '0.45', '3', '', '2016'],
    ]);
    final i = p.items.single;
    expect(p.binders.single.name, 'Komiya');
    expect((i.name, i.setName, i.number, i.ref), ('Lugulabre', 'XY Offensive Vapeur', '50', 'STS 50'));
    expect((i.status, i.price, i.origin), (Status.owned, 0.45, Origin.unknown));
    expect((i.variant, i.condition, i.language, i.rarity), ('Reverse', 'NM', 'FR', 'HR'));
    expect(i.binderIds, [p.binders.single.id]);
  });

  test('LOC donne le statut et le propriétaire', () {
    final p = read([
      ['A', 'PANIER'],
      ['B', 'LISTE'],
      ['C', '-'],
      ['D', ''],
      ['E', 'BONUS'],
      ['F', 'Y'],
    ]);
    expect(p.items.map((i) => i.status), [
      Status.basket,
      Status.wanted,
      Status.missing,
      Status.missing,
      Status.missing,
      Status.owned,
    ]);
    expect(p.binders.single.personId, 'y');
    expect(p.items.map((i) => i.personId).toSet(), {'y'});
    expect(p.items[4].note, 'Bonus');
  });

  test('un R suffit pour que le classeur soit à moi', () {
    final p = read([
      ['A', 'R'],
      ['B', 'Y'],
      ['C', 'L'],
    ]);
    expect(p.binders.single.personId, 'moi');
    expect(p.items.map((i) => i.personId), ['moi', 'y', 'l']);
  });

  test('la colonne COMM sépare prix, provenance et remarque', () {
    expect(readComment('12,5').price, 12.5);
    expect(readComment('Booster').origin, Origin.booster);
    expect(readComment('LBC').origin, Origin.leboncoin);
    expect(readComment('Leboncoin').origin, Origin.leboncoin);
    expect((readComment('Collec léa').origin, readComment('Collec léa').detail), (Origin.friend, 'Léa'));
    expect((readComment('COLLEC').origin, readComment('COLLEC').detail), (Origin.friend, ''));
    expect((readComment('PROBLEME').price, readComment('PROBLEME').note), (null, 'PROBLEME'));
    expect(readComment('?').note, 'Prix à vérifier');
    expect(readComment('-').note, '');
  });

  test('titres particuliers', () {
    expect(splitTitle('Ito (Zénith Suprême GG19)'), (name: 'Ito', setName: 'Zénith Suprême', number: 'GG19'));
    expect(splitTitle('Abo (Écarlate et Violet 151 023)'), (
      name: 'Abo',
      setName: 'Écarlate et Violet 151',
      number: '023',
    ));
    expect(splitTitle('イワーク (拡張シート)'), (name: 'イワーク', setName: '拡張シート', number: ''));
    expect(splitTitle('Sans parenthèse'), (name: 'Sans parenthèse', setName: '', number: ''));
    expect(
      read([
        ['Q_(L_Appel_21)', 'R'],
      ]).items.single.name,
      'Q',
    );
  });

  test('provenance rangée dans la colonne de la langue', () {
    final i = read([
      ['A (X 1)', 'R', '', 'GD +', '', '', 'Leboncoin', '3'],
    ]).items.single;
    expect((i.origin, i.price, i.language, i.condition), (Origin.leboncoin, 3.0, '', 'GD'));
  });

  test('second tableau d’objets sur le même onglet', () {
    final p = importer.read([
      const SheetTab('KOMIYA', [
        ['DESCRIPTION', 'LOC', 'COMM', '', 'DESCRIPTION', 'LOC', 'TYPE', 'ETAT', 'COMM', 'Column 6'],
        ['A (X 1)', 'R', '1', '', 'Carte postale 2002', '', 'CARTE POSTALE', '', '', 'https://exemple.fr'],
        ['', '', '', '', 'Sleeves', 'R', 'SLEEVE', '-', '2.9'],
      ]),
    ]);
    expect(p.items.map((i) => (i.name, i.objectType, i.status, i.price)), [
      ('A', '', Status.owned, 1.0),
      ('Carte postale 2002', 'carte postale', Status.missing, null),
      ('Sleeves', 'sleeve', Status.owned, 2.9),
    ]);
  });

  test('onglets cachés ou sans colonnes connues laissés de côté', () {
    final p = importer.read([
      const SheetTab('Caché', [
        header,
        ['A', 'R'],
      ], hidden: true),
      const SheetTab('Notes', [
        ['Nom', 'Style'],
      ]),
      const SheetTab('Vide', []),
    ]);
    expect(p.binders, isEmpty);
    expect(p.skipped, ['Notes']);
  });
}
