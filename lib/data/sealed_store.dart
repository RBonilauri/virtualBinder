import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;
import 'package:virtualbinder/data/catalog_store.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

/// Un produit scellé de Cardmarket : sa fiche, son nom anglais (« Perfect Order Elite Trainer
/// Box ») et sa catégorie (« Elite Trainer Boxes »).
typedef SealedProduct = ({int id, String name, String kind});

/// Les produits scellés Cardmarket par set du catalogue, publiés chaque nuit avec les prix.
/// Gardés sur le téléphone pour marcher sans réseau.
class SealedStore {
  new(this.cache, this.client);

  final File cache;
  final http.Client client;

  Future<Map<String, List<SealedProduct>>> load() async {
    try {
      final response = await client.get(Uri.parse('$catalogUrl/scelle.json.gz')).timeout(const Duration(seconds: 40));
      if (response.statusCode == 200) {
        final text = utf8.decode(gzip.decode(response.bodyBytes));
        await cache.parent.create(recursive: true);
        await cache.writeAsString(text, flush: true);
        return parse(text);
      }
    } on Object {
      // Hors réseau : la copie d'hier.
    }
    if (cache.existsSync()) {
      try {
        return parse(await cache.readAsString());
      } on FormatException {
        return const {};
      }
    }
    return const {};
  }

  static Map<String, List<SealedProduct>> parse(String text) {
    final sets = (jsonDecode(text) as Map<String, dynamic>)['sets'] as Map<String, dynamic>;
    return {
      for (final MapEntry(:key, :value) in sets.entries)
        key: [
          for (final p in (value as List).cast<List<dynamic>>())
            (id: (p[0] as num).toInt(), name: p[1] as String, kind: p[2] as String),
        ],
    };
  }
}

/// Les catégories Cardmarket qui répondent à chaque genre de l'app.
const _categories = {
  'Booster': {'Booster'},
  'ETB': {'Elite Trainer Boxes'},
  'Display': {'Display'},
  'Mini tin': {'Tins'},
  'Tin': {'Tins'},
  'Coffret': {'Box Set', 'Theme Decks', 'Trainer Kits'},
  'Blister': {'Blisters'},
};

/// Les produits Cardmarket d'un genre, pour une extension ; tous pour « Autre ».
List<SealedProduct> productsFor(List<SealedProduct> inSet, String kind) {
  final wanted = _categories[kind];
  final list = [
    for (final p in inSet)
      if (wanted == null || wanted.contains(p.kind)) p,
  ];
  bool mini(SealedProduct p) => fold(p.name).contains('mini tin');
  return switch (kind) {
    'Mini tin' => list.where(mini).toList(),
    'Tin' => list.whereNot(mini).toList(),
    _ => list,
  };
}

/// Le produit à choisir d'office : le seul du genre une fois écartés les lots (« Case »,
/// « Display » de mini tins, « 18 Boosters ») et les éditions Pokémon Center. Null si le doute
/// reste.
SealedProduct? obvious(List<SealedProduct> candidates) {
  final plain = [
    for (final p in candidates)
      if (!RegExp(r'\bcase\b|pokemon center|\(\d+ (cards|boosters)\)|display|sleeved|fun pack').hasMatch(fold(p.name)))
        p,
  ];
  return plain.length == 1 ? plain.single : null;
}

/// Le set du catalogue d'un produit noté avec son extension en toutes lettres.
String? setIdOf(Item item, Map<String, String> setIdByName) => setIdByName[fold(item.setName)];

/// Relie à Cardmarket les produits scellés qui ne le sont pas, quand le choix est évident.
List<Item> linkSealedItems(
  List<Item> items,
  Map<String, List<SealedProduct>> catalog,
  Map<String, String> setIdByName,
) => [
  for (final item in items)
    if (item.isSealed && item.catalogId == null)
      if (setIdOf(item, setIdByName) case final set? when catalog[set] != null)
        if (obvious(productsFor(catalog[set]!, item.sealed)) case final p?)
          item.copyWith(catalogId: () => 'cm:${p.id}')
        else
          item
      else
        item
    else
      item,
];
