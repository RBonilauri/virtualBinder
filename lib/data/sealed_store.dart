import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;
import 'package:virtualbinder/data/catalog_store.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

/// Un produit scellé de Cardmarket : sa fiche, son nom anglais (« Perfect Order Elite Trainer
/// Box ») et sa catégorie (« Elite Trainer Boxes »).
typedef SealedProduct = ({int id, String name, String kind});

/// Les produits scellés Cardmarket par set du catalogue, publiés chaque nuit avec les prix.
/// La clé `""` réunit ceux d'aucun set (collections, coffrets, tins que Cardmarket range dans
/// des extensions fourre-tout). Gardés sur le téléphone pour marcher sans réseau.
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
  'Bundle': {'Display'},
  'Mini tin': {'Tins'},
  'Tin': {'Tins'},
  'Coffret': {'Box Set', 'Theme Decks', 'Trainer Kits'},
  'Collection': {'Box Set'},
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
  bool collection(SealedProduct p) => fold(p.name).contains('collection');
  return switch (kind) {
    'Bundle' => list.where(isBundle).toList(),
    'Display' => list.whereNot(isBundle).toList(),
    'Collection' => list.where(collection).toList(),
    'Mini tin' => list.where(mini).toList(),
    'Tin' => list.whereNot(mini).toList(),
    _ => list,
  };
}

/// Un bundle de boosters (6 boosters, rangé par Cardmarket parmi les displays), pas le
/// carton de bundles.
bool isBundle(SealedProduct p) {
  final name = fold(p.name);
  return name.contains('booster bundle') && !RegExp(r'\b(display|case)\b').hasMatch(name);
}

/// Le genre de l'app d'un produit Cardmarket.
String kindOf(SealedProduct p) {
  final name = fold(p.name);
  return switch (p.kind) {
    'Booster' => 'Booster',
    'Elite Trainer Boxes' => 'ETB',
    'Display' => isBundle(p) ? 'Bundle' : 'Display',
    'Tins' => name.contains('mini tin') ? 'Mini tin' : 'Tin',
    'Blisters' => 'Blister',
    'Box Set' when name.contains('collection') => 'Collection',
    'Box Set' || 'Theme Decks' || 'Trainer Kits' => 'Coffret',
    _ => 'Autre',
  };
}

/// Un produit trouvé par [searchSealed] et son set du catalogue (`""` pour aucun).
typedef SealedHit = ({String setId, SealedProduct product});

/// Le produit de fiche [id], où qu'il soit rangé.
SealedHit? sealedById(Map<String, List<SealedProduct>> catalog, int id) {
  for (final MapEntry(:key, :value) in catalog.entries) {
    for (final p in value) {
      if (p.id == id) return (setId: key, product: p);
    }
  }
  return null;
}

/// Mots courants des noms Cardmarket, du français vers l'anglais.
const _frenchWords = {
  'jour': 'day',
  'boite': 'box',
  'coffret': 'collection',
  'strategies': 'build',
  'combats': 'battle',
  'dresseur': 'trainer',
  'premier': 'first',
  'premiers': 'first',
  'partenaire': 'partner',
  'partenaires': 'partner',
  'serie': 'series',
  'centre': 'center',
  'etb': 'elite trainer box',
  'presentoir': 'display',
  'paquet': 'booster',
  'pochette': 'blister',
  'lot': 'bundle',
  'pack': 'bundle',
};

const _skipped = {'de', 'du', 'des', 'la', 'le', 'les', 'et', 'l', 'd', 'a', 'en', 'pour', 'avec'};

/// Les noms français des Pokémon vers l'anglais (« dracaufeu » → « charizard »), tirés des
/// cartes qui existent dans les deux langues, quand un seul mot des deux noms diffère ; le
/// plus fréquent l'emporte.
Map<String, String> frenchWords(Iterable<CatalogCard> fr, Iterable<CatalogCard> en) {
  final english = {for (final c in en) c.id: fold(c.name)};
  final votes = <String, Map<String, int>>{};
  for (final card in fr) {
    final other = english[card.id];
    if (other == null) continue;
    final a = fold(card.name).split(' ');
    final b = other.split(' ');
    if (a.length != b.length) continue;
    final differ = [
      for (var i = 0; i < a.length; i++)
        if (a[i] != b[i]) i,
    ];
    // Un seul mot change (« Méga-Dracaufeu X ex », « Mega Charizard X ex ») : c'est le nom.
    if (differ.length != 1 || a[differ.single].length < 3) continue;
    final per = votes.putIfAbsent(a[differ.single], () => {});
    per[b[differ.single]] = (per[b[differ.single]] ?? 0) + 1;
  }
  return {
    for (final MapEntry(:key, :value) in votes.entries)
      key: value.entries.reduce((x, y) => y.value > x.value ? y : x).key,
  };
}

/// Les produits dont le nom, ou le nom de l'extension, contient chaque mot cherché au début
/// d'un mot ; les mots français passent aussi par [words] (Pokémon) et quelques mots courants.
/// Les produits simples d'abord (ni lot, ni présentoir, ni pièce), puis les plus récents.
List<SealedHit> searchSealed(
  Map<String, List<SealedProduct>> catalog,
  String query, {
  Map<String, String> words = const {},
  Map<String, String> setNames = const {},
  int limit = 20,
}) {
  final wanted = [
    for (final w in fold(query).split(' '))
      if (w.isNotEmpty && !_skipped.contains(w)) w,
  ];
  if (wanted.isEmpty) return const [];
  final hits = <SealedHit>[];
  for (final MapEntry(key: setId, value: products) in catalog.entries) {
    final setText = fold(setNames[setId] ?? '');
    for (final p in products) {
      final hay = ' ${fold(p.name)} $setText ';
      // « boosters » trouve aussi « Booster ».
      bool has(String w) =>
          hay.contains(' $w') || (w.length > 3 && w.endsWith('s') && hay.contains(' ${w.substring(0, w.length - 1)} '));
      // « pack de 6 boosters » : le 6 d'un bundle n'est pas dans son nom.
      if (wanted.every(
        (w) => has(w) || (w == '6' && isBundle(p)) || [words[w], _frenchWords[w]].any((t) => t != null && has(t)),
      )) {
        hits.add((setId: setId, product: p));
      }
    }
  }
  int rank(SealedHit h) =>
      {'Coins', 'PCG Set', 'Lot'}.contains(h.product.kind) ? 2 : (_bundle.hasMatch(fold(h.product.name)) ? 1 : 0);
  hits.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : b.product.id.compareTo(a.product.id);
  });
  return hits.take(limit).toList();
}

final _bundle = RegExp(r'\bcase\b|pokemon center|\(\d+ (cards|boosters)\)|display|sleeved|fun pack');

/// Le produit à choisir d'office : le seul du genre une fois écartés les lots (« Case »,
/// « Display » de mini tins, « 18 Boosters ») et les éditions Pokémon Center. Null si le doute
/// reste.
SealedProduct? obvious(List<SealedProduct> candidates) {
  final plain = [
    for (final p in candidates)
      if (!_bundle.hasMatch(fold(p.name))) p,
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
