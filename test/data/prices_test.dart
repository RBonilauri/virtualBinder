import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

void main() {
  final price = MarketPrice(at: DateTime(2026, 12, 29), normal: 10, holo: 20);
  Item card({String condition = '', String variant = '', String object = ''}) => Item(
    id: '1',
    personId: 'moi',
    name: 'Lugulabre',
    catalogId: 'fr:xy11-50',
    condition: condition,
    variant: variant,
    objectType: object,
  );

  group('valeur selon l’état', () {
    test('NM et MT au prix de la tendance', () {
      expect(valueOf(card(condition: 'NM'), price), 10);
      expect(valueOf(card(condition: 'MT'), price), 10);
    });

    test('un état non noté compte comme NM', () {
      expect(valueOf(card(), price), 10);
    });

    test('plus la carte est abîmée, moins elle vaut', () {
      final values = [for (final c in conditions) valueOf(card(condition: c), price)!];
      expect(values, [10, 10, 8.5, 7, 6, 4.5, 3]);
    });

    test('la reverse prend le prix brillant, décoté aussi', () {
      expect(valueOf(card(condition: 'EX', variant: 'Reverse'), price), 17);
    });

    test('pas de valeur sans prix fiable', () {
      expect(valueOf(card(), null), isNull);
      expect(valueOf(card(variant: 'Poké Ball'), price), isNull);
      expect(valueOf(card(object: 'carte postale'), price), isNull);
    });
  });

  test('sans prix Cardmarket, la carte vaut au moins son prix payé', () {
    final promo = card(variant: 'Poké Ball').copyWith(price: () => 12);
    expect(valueOf(promo, price), 12);
    expect(isEstimate(promo, price), isTrue);
    expect(valueOf(card().copyWith(price: () => 12), null), 12);
    // Avec un prix Cardmarket, c'est lui qui compte, même plus bas que le prix payé.
    expect(valueOf(card().copyWith(price: () => 12), price), 10);
    expect(isEstimate(card().copyWith(price: () => 12), price), isFalse);
    // Ni prix Cardmarket ni prix payé : pas de valeur, jamais 0.
    expect(valueOf(card(), null), isNull);
    expect(valueOf(card(object: 'peluche').copyWith(price: () => 12), null), isNull);
  });

  test('chaque version va chercher le bon prix', () {
    expect(versionKind(''), VersionKind.normal);
    expect(versionKind('Holo'), VersionKind.normal);
    for (final v in ['Reverse', 'Holo stamp', 'Tampon', '1e edition', '1ère édition', '1st Edition']) {
      expect(versionKind(v), VersionKind.reverse, reason: v);
    }
    for (final v in ['Master ball', 'Poké Ball', 'Cosmos', 'Staff']) {
      expect(versionKind(v), VersionKind.other, reason: v);
    }
  });

  test('écart depuis l’achat', () {
    expect(gap(4.5, 15), '+4,50\u00A0€ depuis l’achat (+30 %)');
    expect(gap(-5, 20), '−5\u00A0€ depuis l’achat (−25 %)');
    expect(gap(0, 3), '0\u00A0€ depuis l’achat (0 %)');
  });

  test('seules les cartes possédées ou cherchées, et reconnues, ont leur prix relevé', () {
    const library = Library(
      people: [Person(id: 'moi', name: 'Moi')],
      items: [
        Item(id: '1', personId: 'moi', name: 'A', catalogId: 'fr:a-1'),
        Item(id: '2', personId: 'moi', name: 'B', catalogId: 'fr:b-1', status: Status.wanted),
        Item(id: '3', personId: 'moi', name: 'C'),
        Item(id: '4', personId: 'moi', name: 'D', catalogId: 'fr:d-1', objectType: 'peluche'),
        Item(id: '5', personId: 'moi', name: 'E', catalogId: 'fr:e-1', status: Status.missing),
      ],
    );
    expect(ownedCatalogIds(library), {'fr:a-1', 'fr:b-1'});
  });
}
