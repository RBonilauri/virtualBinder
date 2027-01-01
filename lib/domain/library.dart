import 'dart:math';

import 'package:collection/collection.dart';

/// Où en est une carte. Seul [owned] compte dans « j'en ai tant sur tant ».
enum Status {
  owned('Je l’ai'),
  basket('Au panier'),
  wanted('Je la cherche'),
  missing('Manquante');

  new(this.label);
  final String label;
}

/// D'où vient une carte. Séparé du prix : dans le tableur, les deux partageaient une colonne.
enum Origin {
  unknown('Non notée'),
  booster('Booster'),
  friend('Un ami'),
  cardmarket('Cardmarket'),
  leboncoin('Leboncoin'),
  ebay('eBay'),
  mercari('Mercari'),
  other('Autre');

  new(this.label);
  final String label;
}

const conditions = ['MT', 'NM', 'EX', 'GD', 'LP', 'PL', 'PO'];

/// Codes du tableur vers leur nom.
const languages = {
  'FR': 'Français',
  'EN': 'Anglais',
  'JP': 'Japonais',
  'IN': 'Indonésien',
  'TH': 'Thaï',
  'CH': 'Chinois',
  'AL': 'Allemand',
};

final _random = Random.secure();

String newId() => List.generate(16, (_) => _random.nextInt(16).toRadixString(16)).join();

/// Quelqu'un dont on tient la collection. Le premier est le propriétaire du téléphone.
class Person {
  const new({required this.id, required this.name});

  factory fromJson(Map<String, dynamic> j) => Person(id: j['id'] as String, name: j['name'] as String);

  final String id;
  final String name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class Binder {
  const new({
    required this.id,
    required this.personId,
    required this.name,
    this.color = 0,
    this.illustrator,
    this.listId,
  });

  factory fromJson(Map<String, dynamic> j) => Binder(
    id: j['id'] as String,
    personId: j['person'] as String,
    name: j['name'] as String,
    color: j['color'] as int? ?? 0,
    illustrator: j['illustrator'] as String?,
    listId: j['list'] as String?,
  );

  final String id;
  final String personId;
  final String name;
  final int color;

  /// Rempli, l'app peut proposer toutes les cartes de cet illustrateur.
  final String? illustrator;

  /// L'onglet-collection où ce classeur est rangé (une collection partagée…) ; null pour
  /// l'onglet « Collection ».
  final String? listId;

  Binder copyWith({
    String? personId,
    String? name,
    int? color,
    String? Function()? illustrator,
    String? Function()? listId,
  }) => Binder(
    id: id,
    personId: personId ?? this.personId,
    name: name ?? this.name,
    color: color ?? this.color,
    illustrator: illustrator == null ? this.illustrator : illustrator(),
    listId: listId == null ? this.listId : listId(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'person': personId,
    'name': name,
    'color': color,
    if (illustrator != null) 'illustrator': illustrator,
    if (listId != null) 'list': listId,
  };
}

/// Un onglet de l'accueil créé par Pickles. Deux genres : une collection à classeurs, comme
/// l'onglet « Collection » (une collection partagée avec d'autres…), quand [shelf] ; sinon
/// une liste de cartes à plat, comme « Vrac » (« À vendre », « Prêtées »…), où une
/// carte entre par une étiquette et garde ses classeurs.
class CardList {
  const new({required this.id, required this.personId, required this.name, this.shelf = false});

  factory fromJson(Map<String, dynamic> j) => CardList(
    id: j['id'] as String,
    personId: j['person'] as String,
    name: j['name'] as String,
    shelf: j['kind'] == 'classeurs',
  );

  final String id;
  final String personId;
  final String name;
  final bool shelf;

  CardList copyWith({String? name}) => CardList(id: id, personId: personId, name: name ?? this.name, shelf: shelf);

  Map<String, dynamic> toJson() => {'id': id, 'person': personId, 'name': name, if (shelf) 'kind': 'classeurs'};
}

/// Les genres de produits scellés, dans l'ordre où l'app les propose.
const sealedKinds = [
  'Booster',
  'ETB',
  'Mini tin',
  'Tin',
  'Coffret',
  'Collection',
  'Bundle',
  'Display',
  'Blister',
  'Autre',
];

/// Une carte, un objet (carte postale, peluche…) quand [objectType] est rempli, ou un produit
/// scellé quand [sealed] l'est.
class Item {
  const new({
    required this.id,
    required this.personId,
    required this.name,
    this.binderIds = const [],
    this.listIds = const [],
    this.status = Status.owned,
    this.setName = '',
    this.number = '',
    this.ref = '',
    this.catalogId,
    this.language = '',
    this.variant = '',
    this.condition = '',
    this.rarity = '',
    this.quantity = 1,
    this.price,
    this.origin = Origin.unknown,
    this.originDetail = '',
    this.note = '',
    this.objectType = '',
    this.sealed = '',
    this.addedAt,
  });

  factory fromJson(Map<String, dynamic> j) => Item(
    id: j['id'] as String,
    personId: j['person'] as String,
    name: j['name'] as String,
    binderIds: (j['binders'] as List? ?? const []).cast<String>(),
    listIds: (j['lists'] as List? ?? const []).cast<String>(),
    status: Status.values.asNameMap()[j['status']] ?? Status.missing,
    setName: j['set'] as String? ?? '',
    number: j['number'] as String? ?? '',
    ref: j['ref'] as String? ?? '',
    catalogId: j['catalog'] as String?,
    language: j['language'] as String? ?? '',
    variant: j['variant'] as String? ?? '',
    condition: j['condition'] as String? ?? '',
    rarity: j['rarity'] as String? ?? '',
    quantity: j['quantity'] as int? ?? 1,
    price: (j['price'] as num?)?.toDouble(),
    origin: Origin.values.asNameMap()[j['origin']] ?? Origin.unknown,
    originDetail: j['originDetail'] as String? ?? '',
    note: j['note'] as String? ?? '',
    objectType: j['object'] as String? ?? '',
    sealed: j['sealed'] as String? ?? '',
    addedAt: DateTime.tryParse(j['addedAt'] as String? ?? ''),
  );

  final String id;
  final String personId;
  final String name;
  final List<String> binderIds;

  /// Les onglets où Pickles a rangé cette carte, en plus de ses classeurs.
  final List<String> listIds;
  final Status status;
  final String setName;
  final String number;
  final String ref;

  /// `langue:identifiant TCGdex`, par exemple `fr:xy11-50`.
  final String? catalogId;
  final String language;
  final String variant;
  final String condition;
  final String rarity;
  final int quantity;

  /// Prix payé pour un exemplaire. Vide = non noté, jamais zéro par défaut.
  final double? price;
  final Origin origin;
  final String originDetail;
  final String note;
  final String objectType;
  final DateTime? addedAt;

  bool get isObject => objectType.isNotEmpty;

  /// Rempli pour un produit scellé : son genre (« ETB », « Booster »…, voir [sealedKinds]).
  /// [name] dit alors le produit, [setName] son extension.
  final String sealed;

  bool get isSealed => sealed.isNotEmpty;

  /// Une vraie carte : ni objet, ni produit scellé.
  bool get isCard => !isObject && !isSealed;

  /// L'identifiant sans la langue : FR et EN d'une même carte partagent l'illustration.
  String? get artworkId => catalogId?.substring(catalogId!.indexOf(':') + 1);

  String get originLabel => switch (origin) {
    Origin.friend when originDetail.isNotEmpty => 'Collec de $originDetail',
    Origin.other when originDetail.isNotEmpty => originDetail,
    _ => origin.label,
  };

  Item copyWith({
    String? personId,
    String? name,
    List<String>? binderIds,
    List<String>? listIds,
    Status? status,
    String? setName,
    String? number,
    String? ref,
    String? Function()? catalogId,
    String? language,
    String? variant,
    String? condition,
    String? rarity,
    int? quantity,
    double? Function()? price,
    Origin? origin,
    String? originDetail,
    String? note,
    String? objectType,
    String? sealed,
  }) => Item(
    id: id,
    personId: personId ?? this.personId,
    name: name ?? this.name,
    binderIds: binderIds ?? this.binderIds,
    listIds: listIds ?? this.listIds,
    status: status ?? this.status,
    setName: setName ?? this.setName,
    number: number ?? this.number,
    ref: ref ?? this.ref,
    catalogId: catalogId == null ? this.catalogId : catalogId(),
    language: language ?? this.language,
    variant: variant ?? this.variant,
    condition: condition ?? this.condition,
    rarity: rarity ?? this.rarity,
    quantity: quantity ?? this.quantity,
    price: price == null ? this.price : price(),
    origin: origin ?? this.origin,
    originDetail: originDetail ?? this.originDetail,
    note: note ?? this.note,
    objectType: objectType ?? this.objectType,
    sealed: sealed ?? this.sealed,
    addedAt: addedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'person': personId,
    'name': name,
    'binders': binderIds,
    if (listIds.isNotEmpty) 'lists': listIds,
    'status': status.name,
    if (setName.isNotEmpty) 'set': setName,
    if (number.isNotEmpty) 'number': number,
    if (ref.isNotEmpty) 'ref': ref,
    if (catalogId != null) 'catalog': catalogId,
    if (language.isNotEmpty) 'language': language,
    if (variant.isNotEmpty) 'variant': variant,
    if (condition.isNotEmpty) 'condition': condition,
    if (rarity.isNotEmpty) 'rarity': rarity,
    if (quantity != 1) 'quantity': quantity,
    if (price != null) 'price': price,
    if (origin != Origin.unknown) 'origin': origin.name,
    if (originDetail.isNotEmpty) 'originDetail': originDetail,
    if (note.isNotEmpty) 'note': note,
    if (objectType.isNotEmpty) 'object': objectType,
    if (sealed.isNotEmpty) 'sealed': sealed,
    if (addedAt != null) 'addedAt': addedAt!.toIso8601String(),
  };
}

class Tally {
  const new({required this.owned, required this.total, required this.spent});

  factory of(Iterable<Item> items) {
    var owned = 0;
    var total = 0;
    var spent = 0.0;
    for (final item in items) {
      total++;
      if (item.status != Status.owned) continue;
      owned++;
      spent += (item.price ?? 0) * item.quantity;
    }
    return Tally(owned: owned, total: total, spent: spent);
  }

  final int owned;
  final int total;
  final double spent;

  double get ratio => total == 0 ? 0 : owned / total;
}

/// Tout ce que l'app enregistre. Immuable : chaque geste en fabrique une nouvelle version.
class Library {
  const new({required this.people, this.binders = const [], this.items = const [], this.lists = const []});

  factory empty() => const Library(
    people: [Person(id: 'moi', name: 'Moi')],
  );

  /// Lève [FormatException] si ce n'est pas une sauvegarde de l'app.
  factory fromJson(Object? source) {
    if (source is! Map<String, dynamic> || source['app'] != 'virtualbinder') {
      throw const FormatException('Ce fichier n’est pas une sauvegarde de virtualBinder.');
    }
    if ((source['format'] as int? ?? 0) > format) {
      throw const FormatException('Cette sauvegarde vient d’une version plus récente de l’app.');
    }
    try {
      List<T> read<T>(String key, T Function(Map<String, dynamic>) make) =>
          (source[key] as List).map((e) => make(e as Map<String, dynamic>)).toList();
      final library = Library(
        people: read('people', Person.fromJson),
        binders: read('binders', Binder.fromJson),
        items: read('items', Item.fromJson),
        // Format 1 : pas encore d'onglets.
        lists: source['lists'] == null ? const [] : read('lists', CardList.fromJson),
      );
      if (library.people.isEmpty) throw const FormatException('Cette sauvegarde est vide.');
      return library;
    } on TypeError {
      throw const FormatException('Cette sauvegarde est abîmée.');
    }
  }

  static const format = 4;

  final List<Person> people;
  final List<Binder> binders;
  final List<Item> items;
  final List<CardList> lists;

  Person person(String id) => people.firstWhereOrNull((p) => p.id == id) ?? people.first;
  Binder? binder(String id) => binders.firstWhereOrNull((b) => b.id == id);
  Item? item(String id) => items.firstWhereOrNull((i) => i.id == id);

  List<Binder> bindersOf(String personId) => binders.where((b) => b.personId == personId).toList();
  List<Item> itemsOf(String personId) => items.where((i) => i.personId == personId).toList();
  List<CardList> listsOf(String personId) => lists.where((l) => l.personId == personId).toList();
  CardList? list(String id) => lists.firstWhereOrNull((l) => l.id == id);
  List<Item> itemsInList(String listId) => items.where((i) => i.listIds.contains(listId)).toList();
  List<Item> itemsIn(String binderId) => items.where((i) => i.binderIds.contains(binderId)).toList();

  /// La ligne « cherchée » ou « au panier » que cette carte vient remplir, s'il y en a une.
  Item? slotFor(Item item) => item.catalogId == null
      ? null
      : items.firstWhereOrNull(
          (i) =>
              i.id != item.id &&
              i.personId == item.personId &&
              i.status != Status.owned &&
              i.artworkId == item.artworkId &&
              i.variant.toLowerCase() == item.variant.toLowerCase(),
        );

  /// Les autres versions de la même carte (normale, reverse…) qui manquent encore.
  List<Item> lackingVersions(Item item) => [
    for (final i in items)
      if (i.id != item.id &&
          i.personId == item.personId &&
          (i.status == Status.wanted || i.status == Status.missing) &&
          i.variant.toLowerCase() != item.variant.toLowerCase() &&
          (item.artworkId != null
              ? i.artworkId == item.artworkId
              : item.number.isNotEmpty && i.number == item.number && i.setName == item.setName))
        i,
  ];

  /// Les amis déjà notés comme provenance, les plus fréquents d'abord.
  List<String> get friends {
    final count = <String, int>{};
    for (final i in items) {
      if (i.origin == Origin.friend && i.originDetail.isNotEmpty) {
        count.update(i.originDetail, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return count.keys.sortedBy<num>((n) => -count[n]!);
  }

  Library copyWith({List<Person>? people, List<Binder>? binders, List<Item>? items, List<CardList>? lists}) => Library(
    people: people ?? this.people,
    binders: binders ?? this.binders,
    items: items ?? this.items,
    lists: lists ?? this.lists,
  );

  Library putItem(Item item) => copyWith(items: _put(items, item, (i) => i.id == item.id));
  Library putBinder(Binder binder) => copyWith(binders: _put(binders, binder, (b) => b.id == binder.id));
  Library putList(CardList list) => copyWith(lists: _put(lists, list, (l) => l.id == list.id));

  /// Les cartes restent : seule l'étiquette de l'onglet disparaît, et ses classeurs
  /// retournent dans l'onglet « Collection ».
  Library removeList(String id) => copyWith(
    lists: lists.where((l) => l.id != id).toList(),
    binders: [
      for (final b in binders)
        if (b.listId == id) b.copyWith(listId: () => null) else b,
    ],
    items: [
      for (final i in items) i.listIds.contains(id) ? i.copyWith(listIds: i.listIds.where((l) => l != id).toList()) : i,
    ],
  );

  /// Transforme les onglets à plat en propriétaires (collections partagées RY, RL…) : un
  /// propriétaire par nom d'onglet, les onglets de même nom fusionnés, un propriétaire
  /// existant de ce nom repris. Les cartes d'un onglet passent à son propriétaire, dans son
  /// vrac : elles sortent des classeurs qui ne sont pas à lui. Rien n'est perdu.
  Library listsToOwners() {
    final flat = lists.where((l) => !l.shelf).toList();
    if (flat.isEmpty) return this;
    final owners = [...people];
    final ownerOf = <String, String>{};
    for (final l in flat) {
      final name = l.name.trim();
      var owner = owners.firstWhereOrNull((p) => p.name.trim().toLowerCase() == name.toLowerCase());
      if (owner == null) {
        owner = Person(id: newId(), name: name);
        owners.add(owner);
      }
      ownerOf[l.id] = owner.id;
    }
    return copyWith(
      people: owners,
      lists: lists.where((l) => l.shelf).toList(),
      items: [
        for (final i in items)
          if (i.listIds.firstWhereOrNull(ownerOf.containsKey) case final from?)
            i.copyWith(
              personId: ownerOf[from],
              listIds: i.listIds.where((id) => !ownerOf.containsKey(id)).toList(),
              binderIds: i.binderIds.where((b) => binder(b)?.personId == ownerOf[from]).toList(),
            )
          else
            i,
      ],
    );
  }

  Library putPerson(Person person) => copyWith(people: _put(people, person, (p) => p.id == person.id));

  Library removeItem(String id) => copyWith(items: items.where((i) => i.id != id).toList());

  /// Les cartes restent : une carte peut être rangée ailleurs.
  Library removeBinder(String id) => copyWith(
    binders: binders.where((b) => b.id != id).toList(),
    items: [
      for (final i in items)
        i.binderIds.contains(id) ? i.copyWith(binderIds: i.binderIds.where((b) => b != id).toList()) : i,
    ],
  );

  /// Change le propriétaire d'un classeur, avec les cartes qui ne sont que dedans.
  Library giveBinder(String id, String personId) {
    final current = binder(id);
    if (current == null) return this;
    return putBinder(current.copyWith(personId: personId)).copyWith(
      items: [
        for (final i in items) i.binderIds.length == 1 && i.binderIds.first == id ? i.copyWith(personId: personId) : i,
      ],
    );
  }

  static List<T> _put<T>(List<T> list, T value, bool Function(T) same) {
    final at = list.indexWhere(same);
    return at < 0 ? [...list, value] : ([...list]..[at] = value);
  }

  Map<String, dynamic> toJson() => {
    'app': 'virtualbinder',
    'format': format,
    'people': [for (final p in people) p.toJson()],
    'binders': [for (final b in binders) b.toJson()],
    'items': [for (final i in items) i.toJson()],
    'lists': [for (final l in lists) l.toJson()],
  };
}
