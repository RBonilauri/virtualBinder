import 'package:flutter_test/flutter_test.dart';
import 'package:virtualbinder/data/sealed_store.dart';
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
}
