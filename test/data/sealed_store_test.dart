import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/data/sealed_store.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';

void main() {
  // Extraits du fichier Cardmarket des produits scellés, 2027-01-01.
  const perfectOrder = <SealedProduct>[
    (id: 865394, name: 'Perfect Order 10 Elite Trainer Box Case', kind: 'Elite Trainer Boxes'),
    (id: 865390, name: 'Perfect Order Elite Trainer Box', kind: 'Elite Trainer Boxes'),
    (id: 865391, name: 'Perfect Order Pokemon Center Elite Trainer Box', kind: 'Elite Trainer Boxes'),
    (id: 865392, name: 'Perfect Order Booster', kind: 'Booster'),
    (id: 865393, name: 'Perfect Order Sleeved Booster', kind: 'Booster'),
    (id: 865396, name: 'Perfect Order 6 Booster Box Case', kind: 'Display'),
    (id: 865395, name: 'Perfect Order Booster Box', kind: 'Display'),
    (id: 865388, name: 'Perfect Order: Riolu Mini Tin', kind: 'Tins'),
    (id: 865389, name: 'Perfect Order: Pikachu Mini Tin', kind: 'Tins'),
  ];

  test('le produit évident, sans les lots ni les éditions Pokémon Center', () {
    expect(obvious(productsFor(perfectOrder, 'ETB'))?.id, 865390);
    expect(obvious(productsFor(perfectOrder, 'Booster'))?.id, 865392);
    expect(obvious(productsFor(perfectOrder, 'Display'))?.id, 865395);
    // Deux mini tins différentes : dans le doute, aucune.
    expect(productsFor(perfectOrder, 'Mini tin'), hasLength(2));
    expect(obvious(productsFor(perfectOrder, 'Mini tin')), isNull);
    expect(productsFor(perfectOrder, 'Tin'), isEmpty);
  });

  test('les ETB déjà notés se relient seuls, par le nom français de l’extension', () {
    final items = [
      const Item(id: 'a', personId: 'moi', name: 'ETB Équilibre Parfait', sealed: 'ETB', setName: 'Équilibre Parfait'),
      const Item(id: 'b', personId: 'moi', name: 'Mini tin', sealed: 'Mini tin', setName: 'Équilibre Parfait'),
      const Item(id: 'c', personId: 'moi', name: 'ETB inconnu', sealed: 'ETB', setName: 'Extension inventée'),
      const Item(id: 'd', personId: 'moi', name: 'Lugulabre'),
    ];
    final linked = linkSealedItems(items, {'me03': perfectOrder}, {'equilibre parfait': 'me03'});
    expect([for (final i in linked) i.catalogId], ['cm:865390', null, null, null]);
  });

  test('lecture du fichier publié', () {
    final parsed = SealedStore.parse(
      '{"date":"2027-01-01","sets":{"me03":[[865390,"Perfect Order Elite Trainer Box","Elite Trainer Boxes"]]}}',
    );
    expect(parsed['me03']!.single, (id: 865390, name: 'Perfect Order Elite Trainer Box', kind: 'Elite Trainer Boxes'));
  });

  // Produits que Cardmarket range hors de toute extension de cartes, 2027-01-01.
  const elsewhere = <SealedProduct>[
    (id: 888922, name: 'First Partner Illustration Collection Series 3', kind: 'Box Set'),
    (id: 859327, name: 'Pokémon Day 2026 Collection', kind: 'Box Set'),
    (id: 870422, name: 'Pokémon Day 2026 Collection Coin', kind: 'Coins'),
    (id: 830071, name: 'Pokémon Center Hiroshima Special Box', kind: 'Box Set'),
    (id: 900001, name: 'Mega Charizard X ex Ultra-Premium Collection', kind: 'Box Set'),
  ];
  const deltaReign = <SealedProduct>[
    (id: 903946, name: 'Delta Reign Build & Battle Box', kind: 'Box Set'),
    (id: 903947, name: 'Delta Reign Build & Battle Box Display', kind: 'Box Set'),
    (id: 903950, name: 'Delta Reign Elite Trainer Box', kind: 'Elite Trainer Boxes'),
    (id: 903960, name: 'Delta Reign Booster Bundle', kind: 'Display'),
    (id: 903961, name: 'Delta Reign Booster Box', kind: 'Display'),
  ];
  const catalog = {'': elsewhere, 'me06': deltaReign, 'me03': perfectOrder};
  const setNames = {'me06': 'Règne Delta Delta Reign', 'me03': 'Équilibre Parfait Perfect Order'};
  List<int> ids(String query, {Map<String, String> words = const {}}) => [
    for (final h in searchSealed(catalog, query, words: words, setNames: setNames)) h.product.id,
  ];

  test('la recherche trouve aussi le scellé rangé hors extension, en français', () {
    expect(ids('first partner serie 3'), [888922]);
    expect(ids('premier partenaire'), [888922]);
    // La pièce vendue seule passe après la collection.
    expect(ids('jour pokemon 2026'), [859327, 870422]);
    expect(ids('hiroshima'), [830071]);
    expect(ids('dracaufeu x ex', words: {'dracaufeu': 'charizard'}), [900001]);
    // Par le nom français de l'extension ; le présentoir après la boîte seule.
    expect(ids('stratégies et combats règne delta'), [903946, 903947]);
    expect(ids('etb equilibre parfait').first, 865390);
    expect(ids('bundle regne delta'), [903960]);
    expect(ids('pack de 6 boosters regne delta'), [903960]);
    expect(ids('lot boosters règne delta'), [903960]);
    expect(ids('zzz'), isEmpty);
    expect(ids('  '), isEmpty);
  });

  test('le genre de l’app se déduit du produit', () {
    expect([for (final p in elsewhere) kindOf(p)], ['Collection', 'Collection', 'Autre', 'Coffret', 'Collection']);
    expect([for (final p in deltaReign) kindOf(p)], ['Coffret', 'Coffret', 'ETB', 'Bundle', 'Display']);
    // Le bundle a son genre : il n'empêche plus de relier d'office la boîte de boosters.
    expect([for (final p in productsFor(deltaReign, 'Bundle')) p.id], [903960]);
    expect(obvious(productsFor(deltaReign, 'Display'))?.id, 903961);
    expect([for (final p in perfectOrder.skip(7)) kindOf(p)], ['Mini tin', 'Mini tin']);
    expect(productsFor(elsewhere, 'Collection'), hasLength(3));
    expect(sealedById(catalog, 903946)?.setId, 'me06');
    expect(sealedById(catalog, 1), isNull);
  });

  test('les noms français des Pokémon vers l’anglais, d’après les cartes', () {
    const set = CatalogSet(id: 'me02', name: 'x', serieId: 'me', serie: 'me');
    CatalogCard card(String lang, String id, String name) =>
        CatalogCard(lang: lang, id: id, name: name, number: '1', set: set);
    final words = frenchWords(
      [card('fr', 'a', 'Méga-Dracaufeu X ex'), card('fr', 'b', 'Dracaufeu'), card('fr', 'c', 'Pikachu de Sacha')],
      [card('en', 'a', 'Mega Charizard X ex'), card('en', 'b', 'Charizard'), card('en', 'c', "Ash's Pikachu")],
    );
    expect(words, {'dracaufeu': 'charizard'});
  });

  test('lecture du fichier publié avec le scellé hors extension', () {
    final parsed = SealedStore.parse(
      '{"date":"2027-01-01","sets":{"":[[859327,"Pokémon Day 2026 Collection","Box Set"]], '
      '"me03":[[865390,"Perfect Order Elite Trainer Box","Elite Trainer Boxes"]]}}',
    );
    expect(parsed['']!.single.id, 859327);
    expect(parsed['me03']!.single.id, 865390);
  });
}
