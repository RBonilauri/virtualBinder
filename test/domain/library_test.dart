import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

void main() {
  const a = Binder(id: 'a', personId: 'moi', name: 'A');
  const b = Binder(id: 'b', personId: 'moi', name: 'B', illustrator: 'Tomokazu Komiya');
  final library = Library.empty()
      .putPerson(const Person(id: 'x', name: 'X'))
      .putBinder(a)
      .putBinder(b)
      .putItem(const Item(id: '1', personId: 'moi', name: 'Une', binderIds: ['a', 'b'], price: 2, quantity: 2))
      .putItem(const Item(id: '2', personId: 'moi', name: 'Deux', binderIds: ['a'], status: Status.basket, price: 9));

  test('aller-retour JSON complet', () {
    final json = jsonEncode(library.toJson());
    expect(jsonEncode(Library.fromJson(jsonDecode(json)).toJson()), json);
  });

  test('refuse un autre fichier, une version future ou un fichier abîmé', () {
    for (final bad in <Object?>[
      null,
      <Object>[],
      <String, dynamic>{'app': 'autre'},
      <String, dynamic>{'app': 'virtualbinder', 'format': 99},
      <String, dynamic>{'app': 'virtualbinder', 'format': 1},
      <String, dynamic>{
        'app': 'virtualbinder',
        'format': 1,
        'people': <Object>[],
        'binders': <Object>[],
        'items': <Object>[],
      },
    ]) {
      expect(() => Library.fromJson(bad), throwsFormatException);
    }
  });

  test('onglets : aller-retour, ancien format lu, suppression sans perte de carte', () {
    final tagged = library
        .putList(const CardList(id: 'v', personId: 'moi', name: 'À vendre'))
        .putItem(library.item('1')!.copyWith(listIds: ['v']));
    final json = jsonEncode(tagged.toJson());
    final back = Library.fromJson(jsonDecode(json));
    expect(jsonEncode(back.toJson()), json);
    expect(back.itemsInList('v').map((i) => i.id), ['1']);
    // Une sauvegarde d'avant les onglets se lit toujours.
    final old = library.toJson()
      ..['format'] = 1
      ..remove('lists');
    expect(Library.fromJson(jsonDecode(jsonEncode(old))).lists, isEmpty);
    // Un onglet-collection et son classeur : aller-retour, puis le classeur revient dans
    // « Collection » quand l'onglet disparaît.
    final shelf = tagged
        .putList(const CardList(id: 'ry', personId: 'moi', name: 'RY', shelf: true))
        .putBinder(const Binder(id: 'p', personId: 'moi', name: 'Partagé', listId: 'ry'));
    final shelfJson = jsonEncode(shelf.toJson());
    expect(jsonEncode(Library.fromJson(jsonDecode(shelfJson)).toJson()), shelfJson);
    expect(shelf.removeList('ry').binder('p')!.listId, isNull);
    final removed = tagged.removeList('v');
    expect(removed.lists, isEmpty);
    expect(removed.item('1')!.listIds, isEmpty);
    expect(removed.items.length, tagged.items.length);
  });

  test('des onglets deviennent des propriétaires, sans perdre de carte', () {
    final before = library
        .putList(const CardList(id: 'a', personId: 'moi', name: 'RY'))
        .putList(const CardList(id: 'b', personId: 'moi', name: 'RY '))
        .putList(const CardList(id: 'c', personId: 'moi', name: 'À vendre'))
        .putItem(library.item('1')!.copyWith(listIds: ['a']))
        .putItem(const Item(id: 'z', personId: 'moi', name: 'Zoroark', listIds: ['b']));
    final after = before.listsToOwners();
    final ry = after.people.where((p) => p.name == 'RY').single;
    expect(after.lists, isEmpty);
    expect(after.items.length, before.items.length);
    expect(after.item('z')!.personId, ry.id);
    // Sortie du classeur qui n'est pas à RY, elle passe dans son vrac.
    expect(after.item('1')!.personId, ry.id);
    expect(after.item('1')!.binderIds, isEmpty);
    expect(after.people.where((p) => p.name == 'À vendre'), hasLength(1));
    // Un propriétaire existant de ce nom est repris.
    final again = before.putPerson(const Person(id: 'ry', name: 'RY')).listsToOwners();
    expect(again.item('z')!.personId, 'ry');
    expect(again.people.where((p) => p.name == 'RY'), hasLength(1));
  });

  test('un produit scellé : aller-retour, ni carte ni objet', () {
    const etb = Item(id: 's', personId: 'moi', name: 'ETB 151', sealed: 'ETB', setName: '151', price: 60);
    expect((etb.isSealed, etb.isCard, etb.isObject), (true, false, false));
    final back = Item.fromJson(jsonDecode(jsonEncode(etb.toJson())) as Map<String, dynamic>);
    expect((back.sealed, back.setName, back.price), ('ETB', '151', 60.0));
  });

  test('le panier ne compte ni comme possédé ni comme dépensé', () {
    final tally = Tally.of(library.itemsIn('a'));
    expect((tally.owned, tally.total, tally.spent), (1, 2, 4.0));
  });

  test('supprimer un classeur garde les cartes', () {
    final next = library.removeBinder('a');
    expect(next.items.length, 2);
    expect(next.item('1')!.binderIds, ['b']);
    expect(next.item('2')!.binderIds, isEmpty);
  });

  test('donner un classeur emporte les cartes qui ne sont que dedans', () {
    final next = library.giveBinder('a', 'x');
    expect(next.binder('a')!.personId, 'x');
    expect(next.item('1')!.personId, 'moi');
    expect(next.item('2')!.personId, 'x');
  });

  test('texte, numéros et prix', () {
    expect(fold('Épée et Bouclier : L’Appel'), 'epee et bouclier l appel');
    expect(fold('ポケモンカード★VS'), 'ポケモンカード vs');
    expect((foldNumber('044'), foldNumber('GG19'), foldNumber('SV038'), foldNumber('00')), ('44', 'gg19', 'sv38', '0'));
    expect(
      (euros(2876), euros(0.45), euros(1234567)),
      ('2\u202F876\u00A0€', '0,45\u00A0€', '1\u202F234\u202F567\u00A0€'),
    );
    expect((parsePrice('12,50 €'), parsePrice(''), parsePrice('-3'), parsePrice('abc')), (12.5, null, null, null));
  });
}
