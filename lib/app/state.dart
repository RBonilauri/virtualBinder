import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:virtualbinder/data/catalog_store.dart';
import 'package:virtualbinder/data/files.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/data/sealed_store.dart';
import 'package:virtualbinder/data/updater.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/sheet_import.dart';
import 'package:virtualbinder/domain/text.dart';

/// Fournis par `main` une fois la collection lue.
final filesProvider = Provider<AppFiles>((ref) => throw UnimplementedError());
final initialLibraryProvider = Provider<Library>((ref) => throw UnimplementedError());

final httpProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Vrai si la dernière écriture a échoué : l'écran d'accueil prévient.
final saveFailedProvider = NotifierProvider<Flag, bool>(Flag.new);

class Flag extends Notifier<bool> {
  @override
  bool build() => false;

  // Une méthode se lit mieux ici qu'un accesseur.
  // ignore: use_setters_to_change_properties
  void set(bool value) => state = value;
}

final libraryProvider = NotifierProvider<LibraryNotifier, Library>(LibraryNotifier.new);

/// Seul endroit où la collection change ; chaque geste est aussitôt enregistré.
class LibraryNotifier extends Notifier<Library> {
  AppFiles get _files => ref.read(filesProvider);

  @override
  Library build() => ref.read(initialLibraryProvider);

  void _commit(Library next) {
    state = next;
    unawaited(
      _files
          .save(next)
          .then((_) => ref.read(saveFailedProvider.notifier).set(false))
          .catchError((Object _) => ref.read(saveFailedProvider.notifier).set(true)),
    );
  }

  void putItem(Item item) => _commit(state.putItem(item));

  /// Relie à Cardmarket les produits scellés dont le produit est évident.
  void linkSealed(Map<String, List<SealedProduct>> catalog, Map<String, String> setIdByName) {
    final items = linkSealedItems(state.items, catalog, setIdByName);
    if (!const ListEquality<Item>().equals(items, state.items)) _commit(state.copyWith(items: items));
  }

  void putBinder(Binder binder) => _commit(state.putBinder(binder));
  void putPerson(Person person) => _commit(state.putPerson(person));
  void removeBinder(String id) => _commit(state.removeBinder(id));
  void putList(CardList list) => _commit(state.putList(list));
  void removeList(String id) => _commit(state.removeList(id));
  void giveBinder(String id, String personId) => _commit(state.giveBinder(id, personId));
  void addItems(List<Item> items) => _commit(state.copyWith(items: [...state.items, ...items]));

  Future<void> removeItem(String id) async {
    _commit(state.removeItem(id));
    await _files.setPhoto(id, null);
  }

  /// Une personne sans rien à elle peut partir ; le propriétaire du téléphone reste.
  bool removePerson(String id) {
    final used = state.binders.any((b) => b.personId == id) || state.items.any((i) => i.personId == id);
    if (used || state.people.first.id == id) return false;
    _commit(state.copyWith(people: state.people.where((p) => p.id != id).toList()));
    return true;
  }

  /// Remplace tout, en gardant de quoi revenir en arrière.
  Future<void> replace(Library next, {Map<String, Uint8List> photos = const {}}) async {
    await _files.keepUndo(state);
    await _files.writePhotos(photos);
    _commit(next);
  }

  Future<void> undoReplace() async {
    _commit(await _files.readUndo());
    await _files.dropUndo();
  }

  /// Relie au catalogue les cartes qui ne le sont pas encore. Rend combien.
  int link(Catalog catalog) {
    var found = 0;
    final items = [
      for (final item in state.items)
        if (item.catalogId == null) _linked(item, catalog, () => found++) else item,
    ];
    final binders = [for (final b in state.binders) _withIllustrator(b, items, catalog)];
    if (found > 0) _commit(state.copyWith(items: items, binders: binders));
    return found;
  }

  Item _linked(Item item, Catalog catalog, void Function() onFound) {
    final card = catalog.match(item);
    if (card == null) return item;
    onFound();
    return item.copyWith(catalogId: () => card.key);
  }

  /// Un classeur dont presque toutes les cartes ont le même illustrateur est le sien.
  Binder _withIllustrator(Binder binder, List<Item> items, Catalog catalog) {
    if (binder.illustrator != null) return binder;
    final names = [
      for (final i in items)
        if (i.binderIds.contains(binder.id)) ?catalog.illustratorOf(i.catalogId),
    ];
    if (names.length < 5) return binder;
    final best = groupBy(names, (n) => n).entries.sortedBy<num>((e) => -e.value.length).first;
    return best.value.length / names.length < 0.9 ? binder : binder.copyWith(illustrator: () => best.key);
  }
}

/// La personne dont on regarde l'étagère.
final currentPersonProvider = NotifierProvider<CurrentPerson, String>(CurrentPerson.new);

class CurrentPerson extends Notifier<String> {
  @override
  String build() => ref.read(libraryProvider).people.first.id;

  // Même raison.
  // ignore: use_setters_to_change_properties
  void show(String id) => state = id;
}

/// Les onglets fixes de l'accueil ; les autres portent l'identifiant d'une liste.
const collectionTab = 'collection';

/// « Vrac » : les cartes rangées ni dans un classeur ni dans un onglet à soi.
const asideTab = 'hors-collection';
const sealedTab = 'scelle';

/// La pastille « Tout » : tous les propriétaires ensemble.
const everyone = 'tout';

/// L'onglet affiché sur l'écran d'accueil.
final shelfTabProvider = NotifierProvider<ShelfTabNotifier, String>(ShelfTabNotifier.new);

class ShelfTabNotifier extends Notifier<String> {
  @override
  String build() => collectionTab;

  // Même raison.
  // ignore: use_setters_to_change_properties
  void show(String tab) => state = tab;
}

final catalogStoreProvider = Provider((ref) => CatalogStore(ref.watch(filesProvider).catalog, ref.watch(httpProvider)));

typedef CatalogState = ({Catalog catalog, bool busy, bool failed, DateTime? updated});

final catalogStateProvider = NotifierProvider<CatalogNotifier, CatalogState>(CatalogNotifier.new);
final catalogProvider = Provider((ref) => ref.watch(catalogStateProvider.select((s) => s.catalog)));

class CatalogNotifier extends Notifier<CatalogState> {
  CatalogStore get _store => ref.read(catalogStoreProvider);

  @override
  CatalogState build() => (catalog: Catalog.empty, busy: false, failed: false, updated: null);

  /// À l'ouverture : d'abord ce qui est sur le téléphone, puis le réseau si ça date.
  Future<void> start() async {
    state = (catalog: state.catalog, busy: true, failed: false, updated: null);
    final catalog = await _store.load();
    final updated = _store.updated;
    state = (catalog: catalog, busy: false, failed: false, updated: updated);
    if (!catalog.isEmpty) ref.read(libraryProvider.notifier).link(catalog);
    final old = updated == null || DateTime.now().difference(updated) > const Duration(days: 3);
    if (catalog.isEmpty || old) await refresh();
  }

  Future<void> refresh() async {
    if (state.busy) return;
    state = (catalog: state.catalog, busy: true, failed: false, updated: state.updated);
    try {
      final changed = await _store.refresh();
      final catalog = changed || state.catalog.isEmpty ? await _store.load() : state.catalog;
      state = (catalog: catalog, busy: false, failed: false, updated: _store.updated);
      if (changed) ref.read(libraryProvider.notifier).link(catalog);
    } on Exception {
      state = (catalog: state.catalog, busy: false, failed: true, updated: state.updated);
    }
  }
}

final priceStoreProvider = Provider((ref) => PriceStore(ref.watch(filesProvider).prices, ref.watch(httpProvider)));

typedef PriceState = ({Map<String, MarketPrice> prices, int done, int total, int failed});

final pricesProvider = NotifierProvider<PricesNotifier, PriceState>(PricesNotifier.new);

class PricesNotifier extends Notifier<PriceState> {
  PriceStore get _store => ref.read(priceStoreProvider);
  bool _stopped = false;
  late Future<void> _ready;

  @override
  PriceState build() {
    ref.onDispose(() => _stopped = true);
    _ready = _load();
    return (prices: const {}, done: 0, total: 0, failed: 0);
  }

  bool get busy => state.done < state.total;

  Future<void> _load() async {
    final saved = await _store.load();
    if (_stopped) return;
    state = (prices: {...saved, ...state.prices}, done: state.done, total: state.total, failed: state.failed);
  }

  /// Cherche les prix de plus d'un jour, six à la fois. [force] : tous, même récents.
  Future<void> refresh(Iterable<String> keys, {bool force = false}) async {
    // Les prix déjà enregistrés d'abord : sinon tout paraîtrait périmé.
    await _ready;
    if (busy || _stopped) return;
    final queue = keys.toSet().where((k) => force || !_store.isFresh(state.prices[k])).toList();
    if (queue.isEmpty) return;
    state = (prices: state.prices, done: 0, total: queue.length, failed: 0);
    var next = 0;
    Future<void> work() async {
      while (next < queue.length && !_stopped) {
        final key = queue[next++];
        MarketPrice? price;
        try {
          price = await _store.fetch(key);
        } on Exception {
          price = null;
        }
        if (_stopped) return;
        state = (
          prices: price == null ? state.prices : {...state.prices, key: price},
          done: state.done + 1,
          total: state.total,
          failed: state.failed + (price == null ? 1 : 0),
        );
      }
    }

    await Future.wait([for (var i = 0; i < 6; i++) work()]);
    if (!_stopped) await _store.save(state.prices);
  }
}

/// Nombre de colonnes des classeurs sur un téléphone : 3, ou 2 pour des cartes plus grandes.
final columnsProvider = NotifierProvider<ColumnsNotifier, int>(ColumnsNotifier.new);

/// Les réglages de l'app, gardés dans un petit fichier ; illisible ou absent : valeurs par défaut.
Map<String, Object?> _readSettings(File file) {
  try {
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  } on Object {
    return {};
  }
}

/// Le fichier fait quelques octets : on l'écrit tout de suite, sans attendre.
void _writeSetting(File file, String key, Object value) {
  try {
    file.writeAsStringSync(jsonEncode({..._readSettings(file), key: value}));
  } on FileSystemException {
    // Le réglage vaut pour cette fois ; il reviendra à sa valeur par défaut au prochain lancement.
  }
}

class ColumnsNotifier extends Notifier<int> {
  File get _file => ref.read(filesProvider).settings;

  @override
  int build() => _readSettings(_file)['colonnes'] == 2 ? 2 : 3;

  void set(int columns) {
    state = columns == 2 ? 2 : 3;
    _writeSetting(_file, 'colonnes', state);
  }
}

/// Reflets sur les cartes, allumés par défaut.
final shineOnProvider = NotifierProvider<ShineOnNotifier, bool>(ShineOnNotifier.new);

class ShineOnNotifier extends Notifier<bool> {
  File get _file => ref.read(filesProvider).settings;

  @override
  bool build() => _readSettings(_file)['reflets'] != false;

  void set({required bool on}) {
    state = on;
    _writeSetting(_file, 'reflets', on);
  }
}

/// Les cartes dont la valeur compte : celles que chacun possède, et celles qu'il cherche
/// (leur coût s'affiche dans l'en-tête du classeur).
Set<String> ownedCatalogIds(Library library) => {
  for (final i in library.items)
    if ((i.status == Status.owned || i.status == Status.wanted) && !i.isObject) ?i.catalogId,
};

final refresherProvider = Provider(Refresher.new);

/// Les produits scellés Cardmarket, par set du catalogue ; vide tant qu'ils ne sont pas lus.
final sealedCatalogProvider = NotifierProvider<SealedCatalogNotifier, Map<String, List<SealedProduct>>>(
  SealedCatalogNotifier.new,
);

class SealedCatalogNotifier extends Notifier<Map<String, List<SealedProduct>>> {
  @override
  Map<String, List<SealedProduct>> build() => const {};

  Future<void> load() async {
    state = await SealedStore(File('${ref.read(filesProvider).root.path}/scelle.json'), ref.read(httpProvider)).load();
    ref.read(libraryProvider.notifier).linkSealed(state, setIdByName(ref.read(catalogProvider)));
  }
}

/// Noms français des Pokémon vers l'anglais, pour chercher le scellé Cardmarket en français.
final frenchWordsProvider = Provider<Map<String, String>>((ref) {
  final catalog = ref.watch(catalogProvider);
  return frenchWords(catalog.langs['fr']?.cards ?? const [], catalog.langs['en']?.cards ?? const []);
});

/// Set du catalogue vers ses noms français et anglais, pour chercher le scellé par extension.
final setNamesProvider = Provider<Map<String, String>>((ref) {
  final catalog = ref.watch(catalogProvider);
  final names = <String, String>{};
  for (final lang in ['fr', 'en']) {
    for (final s in catalog.langs[lang]?.sets ?? const <CatalogSet>[]) {
      names[s.id] = [names[s.id], s.name].nonNulls.join(' ');
    }
  }
  return names;
});

/// Nom d'extension (français ou anglais, sans accents ni casse) vers set du catalogue.
Map<String, String> setIdByName(Catalog catalog) => {
  for (final lang in ['en', 'fr'])
    for (final s in catalog.langs[lang]?.sets ?? const <CatalogSet>[]) fold(s.name): s.id,
};

/// Ce que l'app relance seule à l'ouverture, et en entier quand on tire l'écran vers le bas.
class Refresher {
  const new(this.ref);

  final Ref ref;

  /// À l'ouverture : catalogue s'il date, puis les prix de plus d'un jour.
  Future<void> daily() async {
    await ref.read(catalogStateProvider.notifier).start();
    await ref.read(sealedCatalogProvider.notifier).load();
    await ref.read(pricesProvider.notifier).refresh(ownedCatalogIds(ref.read(libraryProvider)));
  }

  /// Tirer pour rafraîchir : catalogue, tous les prix et nouvelle version de l'app.
  Future<void> now() async {
    await Future.wait([
      ref.read(catalogStateProvider.notifier).refresh(),
      ref.read(updaterProvider.notifier).checkQuietly(),
    ]);
    await ref.read(sealedCatalogProvider.notifier).load();
    await ref.read(pricesProvider.notifier).refresh(ownedCatalogIds(ref.read(libraryProvider)), force: true);
  }
}

/// Lit le tableur choisi et prépare la nouvelle collection, sans rien enregistrer.
Library buildImport(Library current, List<SheetTab> tabs, {required String lName, required String yName}) {
  final me = current.people.first;
  final l = Person(id: newId(), name: lName);
  final y = Person(id: newId(), name: yName);
  final read = SheetImport(meId: me.id, lId: l.id, yId: y.id).read(tabs, now: DateTime.now());
  bool has(Person p) => read.binders.any((b) => b.personId == p.id) || read.items.any((i) => i.personId == p.id);
  return Library(people: [me, if (has(l)) l, if (has(y)) y], binders: read.binders, items: read.items);
}
