import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/domain/card_filter.dart';
import 'package:virtualbinder/domain/library.dart';

void main() {
  const lugulabre = Item(
    id: '1',
    personId: 'moi',
    name: 'Lugulabre',
    setName: 'XY Offensive Vapeur',
    number: '50',
    language: 'FR',
    variant: 'Reverse',
    condition: 'NM',
    quantity: 2,
    origin: Origin.booster,
  );
  const mewtwo = Item(id: '2', personId: 'moi', name: 'Mewtwo', setName: '151', number: '150', language: 'EN');
  const CardFacts holo = (rarity: 'Holo Rare', illustrator: 'Tomokazu Komiya', value: 12);
  const CardFacts plain = (rarity: 'Commune', illustrator: null, value: null);

  test('vide, le filtre garde tout', () {
    expect(CardFilter.none.isEmpty, isTrue);
    expect(CardFilter.none.matches(mewtwo, plain), isTrue);
  });

  test('chaque mot au début d’un mot du nom, de l’extension, du numéro ou de l’illustrateur', () {
    expect(const CardFilter(text: 'lugu').matches(lugulabre, holo), isTrue);
    expect(const CardFilter(text: 'komiya offensive').matches(lugulabre, holo), isTrue);
    expect(const CardFilter(text: '50').matches(lugulabre, holo), isTrue);
    expect(const CardFilter(text: 'gulabre').matches(lugulabre, holo), isFalse);
  });

  test('rareté, extension, langue, version, état, provenance et doubles', () {
    expect(const CardFilter(rarities: {5}).matches(lugulabre, holo), isTrue);
    expect(const CardFilter(rarities: {1, 2}).matches(lugulabre, holo), isFalse);
    expect(const CardFilter(sets: {'151'}).matches(mewtwo, plain), isTrue);
    expect(const CardFilter(sets: {'151'}).matches(lugulabre, holo), isFalse);
    expect(
      const CardFilter(languages: {'FR'}, variants: {'Reverse'}, conditions: {'NM'}).matches(lugulabre, holo),
      isTrue,
    );
    expect(const CardFilter(origins: {Origin.cardmarket}).matches(lugulabre, holo), isFalse);
    expect(const CardFilter(doubles: true).matches(lugulabre, holo), isTrue);
    expect(const CardFilter(doubles: true).matches(mewtwo, plain), isFalse);
  });

  test('valeur du jour entre deux bornes ; sans valeur, pas gardée', () {
    expect(const CardFilter(minValue: 10).matches(lugulabre, holo), isTrue);
    expect(const CardFilter(maxValue: 10).matches(lugulabre, holo), isFalse);
    expect(const CardFilter(minValue: 0).matches(mewtwo, plain), isFalse);
  });

  test('le nombre de choix compte une fois la plage de valeur', () {
    expect(const CardFilter(text: 'a', minValue: 1, maxValue: 5, doubles: true).count, 3);
  });
}
