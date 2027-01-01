import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

const _assets = 'https://assets.tcgdex.net';

/// Une langue du catalogue, telle que `tool/catalogue/build.py` l'écrit.
class LangCatalog {
  const new({required this.lang, required this.sets, required this.illustrators, required this.cards});

  factory fromJson(Map<String, dynamic> j) {
    final sets = [
      for (final s in (j['sets'] as List).cast<List<dynamic>>())
        CatalogSet(
          id: s[0] as String,
          name: s[1] as String,
          serieId: s[2] as String,
          serie: s[3] as String,
          released: s.length > 4 ? DateTime.tryParse((s[4] as String).replaceAll('/', '-')) : null,
          official: s.length > 5 ? (s[5] as num).toInt() : 0,
        ),
    ];
    final illustrators = (j['illustrators'] as List).cast<String>();
    final rarities = (j['rarities'] as List).cast<String>();
    final lang = j['lang'] as String;
    // {numéro de Pokédex : rangs des cartes}, absent des catalogues d'avant la 1.14.0.
    final dexAt = <int, int>{
      for (final MapEntry(:key, :value) in ((j['dex'] as Map?) ?? const {}).entries)
        for (final row in (value as List).cast<num>()) row.toInt(): int.parse(key as String),
    };
    final cards = <CatalogCard>[];
    final rows = (j['cards'] as List).cast<List<dynamic>>();
    for (var at = 0; at < rows.length; at++) {
      final c = rows[at];
      final set = sets[c[0] as int];
      // Les cartes de l'app Pocket n'existent pas en vrai.
      if (set.serieId == 'tcgp') continue;
      final number = c[1] as String;
      final artist = c[3] as int;
      final rarity = c[4] as int;
      final image = c[5];
      cards.add(
        CatalogCard(
          lang: lang,
          id: c.length > 6 ? c[6] as String : '${set.id}-$number',
          name: c[2] as String,
          number: number,
          set: set,
          illustrator: artist < 0 ? null : illustrators[artist],
          rarity: rarity < 0 ? null : rarities[rarity],
          image: switch (image) {
            1 => '$_assets/$lang/${set.serieId}/${set.id}/$number',
            final String url => url,
            _ => null,
          },
          dex: dexAt[at],
        ),
      );
    }
    return LangCatalog(lang: lang, sets: sets, illustrators: illustrators, cards: cards);
  }

  final String lang;
  final List<CatalogSet> sets;
  final List<String> illustrators;
  final List<CatalogCard> cards;
}

class CatalogSet {
  const new({
    required this.id,
    required this.name,
    required this.serieId,
    required this.serie,
    this.released,
    this.official = 0,
  });

  final String id;
  final String name;
  final String serieId;
  final String serie;

  /// Date de sortie de l'extension, quand TCGdex la connaît.
  final DateTime? released;

  /// Nombre officiel de cartes, celui imprimé après la barre (« 73/111 ») ; 0 si inconnu.
  final int official;

  /// « XY Offensive Vapeur », sans répéter la série quand le nom la contient déjà.
  String get fullName =>
      serie.isEmpty || serieId == 'ecard' || fold(name).startsWith(fold(serie)) ? name : '$serie $name';
}

class CatalogCard {
  const new({
    required this.lang,
    required this.id,
    required this.name,
    required this.number,
    required this.set,
    this.illustrator,
    this.rarity,
    this.image,
    this.dex,
  });

  final String lang;
  final String id;
  final String name;
  final String number;
  final CatalogSet set;
  final String? illustrator;
  final String? rarity;
  final String? image;

  /// Numéro du Pokédex national ; nul pour les dresseurs et les énergies.
  final int? dex;

  String get key => '$lang:$id';
}

/// Langue du tableur vers langue du catalogue.
const _catalogLang = {'FR': 'fr', 'EN': 'en', 'JP': 'ja', 'IN': 'id', 'TH': 'th'};
const sheetLang = {'fr': 'FR', 'en': 'EN', 'ja': 'JP', 'id': 'IN', 'th': 'TH'};

class Catalog {
  new(List<LangCatalog> parts) : langs = {for (final p in parts) p.lang: p} {
    for (final part in parts) {
      final cards = _byId[part.lang] = <String, CatalogCard>{};
      for (final card in part.cards) {
        cards[card.id] = card;
        if (card.dex case final dex?) _dexByName.putIfAbsent(fold(card.name), () => dex);
        final group = _group(part.lang);
        _bySetNumber.putIfAbsent('$group|${card.set.id}|${foldNumber(card.number)}', () => []).add(card);
        // Les promos sont numérotées « XY187 » chez TCGdex, « 187 » dans le tableur.
        final digits = RegExp(r'^[a-z]+(\d+)$').firstMatch(foldNumber(card.number))?[1];
        if (digits != null) _bySetNumber.putIfAbsent('$group|${card.set.id}|~$digits', () => []).add(card);
      }
      for (final set in part.sets) {
        if (set.serieId == 'tcgp') continue;
        for (final name in {set.name, set.fullName, '${set.serie} ${set.name}'}) {
          _setsByName.putIfAbsent(_setKey(name), () => {}).add((part.lang, set.id));
          if (set.released case final date?) {
            final known = _releasedBySet[_setKey(name)];
            if (known == null || date.isBefore(known)) _releasedBySet[_setKey(name)] = date;
          }
        }
      }
    }
  }

  static final empty = Catalog(const []);

  final Map<String, LangCatalog> langs;
  final _byId = <String, Map<String, CatalogCard>>{};
  final _bySetNumber = <String, List<CatalogCard>>{};
  final _dexByName = <String, int>{};
  final _setsByName = <String, Set<(String, String)>>{};

  /// Date de sortie par nom d'extension, pour placer une carte que le catalogue ne connaît pas.
  final _releasedBySet = <String, DateTime>{};

  /// Nom français vers noms anglais, pour les sets que TCGdex n'a qu'en anglais.
  late final _english = () {
    final names = <String, Set<String>>{};
    for (final card in langs['fr']?.cards ?? const <CatalogCard>[]) {
      final other = _byId['en']?[card.id];
      if (other != null) names.putIfAbsent(fold(card.name), () => {}).add(other.name);
    }
    return names;
  }();

  bool get isEmpty => langs.isEmpty;
  int get size => langs.values.fold(0, (n, l) => n + l.cards.length);

  CatalogCard? card(String? key) {
    if (key == null) return null;
    final cut = key.indexOf(':');
    return cut < 0 ? null : _byId[key.substring(0, cut)]?[key.substring(cut + 1)];
  }

  /// La même illustration dans une autre langue : FR et EN partagent leurs identifiants.
  CatalogCard? twin(CatalogCard card) => switch (card.lang) {
    'fr' => _byId['en']?[card.id],
    'en' => _byId['fr']?[card.id],
    _ => null,
  };

  /// Adresse de l'image, au besoin celle de l'autre langue. [large] pour la fiche.
  String? imageOf(String? key, {bool large = false}) {
    final found = card(key);
    if (found == null) return null;
    final base = found.image ?? twin(found)?.image;
    return base == null ? null : '$base/${large ? 'high' : 'low'}.webp';
  }

  /// Date de sortie de la carte, celle de son extension.
  DateTime? releasedOf(String? key) => card(key)?.set.released;

  /// Ordre d'un classeur : date de sortie de l'extension, puis extension, numéro dans
  /// l'extension, version (normale, reverse, autres) et nom. Une carte hors catalogue prend la date
  /// de son extension si le catalogue la connaît, sinon elle va à la fin.
  int byRelease(Item a, Item b) {
    final ca = card(a.catalogId);
    final cb = card(b.catalogId);
    final far = DateTime(9999);
    for (final c in [
      (ca?.set.released ?? _releasedBySet[_setKey(a.setName)] ?? far).compareTo(
        cb?.set.released ?? _releasedBySet[_setKey(b.setName)] ?? far,
      ),
      _setIdOf(a, ca).compareTo(_setIdOf(b, cb)),
      compareNumbers(ca?.number ?? a.number, cb?.number ?? b.number),
      _versionRank(a.variant).compareTo(_versionRank(b.variant)),
      a.name.compareTo(b.name),
      a.id.compareTo(b.id),
    ]) {
      if (c != 0) return c;
    }
    return 0;
  }

  /// Numéro de Pokédex d'une carte : celui de sa carte au catalogue, sinon celui d'une carte
  /// du même nom (cartes du tableur pas encore reliées).
  int? dexOf(Item item) => card(item.catalogId)?.dex ?? _dexByName[fold(item.name)];

  /// Par numéro de Pokédex, puis dans l'ordre du classeur ; dresseurs et énergies à la fin.
  int byDex(Item a, Item b) {
    const none = 1 << 30;
    final c = (dexOf(a) ?? none).compareTo(dexOf(b) ?? none);
    return c != 0 ? c : byRelease(a, b);
  }

  String _setIdOf(Item item, CatalogCard? card) =>
      card?.set.id ?? _setsByName[_setKey(item.setName)]?.first.$2 ?? item.setName;

  static int _versionRank(String variant) => switch (variant.toLowerCase().trim()) {
    '' || 'normale' || 'holo' => 0,
    'reverse' => 1,
    _ => 2,
  };

  String? illustratorOf(String? key) {
    final found = card(key);
    return found == null ? null : found.illustrator ?? twin(found)?.illustrator;
  }

  /// Retrouve la carte d'une ligne du tableur. Dans le doute, rien : mieux vaut
  /// une carte sans image qu'une mauvaise carte.
  CatalogCard? match(Item item) {
    if (item.isObject || item.number.isEmpty || item.setName.isEmpty) return null;
    final wanted = _catalogLang[item.language] ?? 'fr';
    final number = foldNumber(item.number);
    final sets = _setsByName[_setKey(item.setName)] ?? const <(String, String)>{};
    List<CatalogCard> look(String n) => {
      for (final (lang, setId) in sets)
        // Les cartes GG, TG et SV ont leur propre set chez TCGdex.
        for (final part in const ['', 'gg', 'tg', 'sv']) ...?_bySetNumber['${_group(lang)}|$setId$part|$n'],
    }.where((c) => _sameName(item.name, c)).toList();
    var right = look(number);
    if (right.isEmpty) right = look('~$number');
    if (right.isEmpty) return null;
    // Deux cartes différentes possibles : on ne choisit pas à la place de Pickles.
    if ({for (final c in right) c.id}.length > 1) return null;
    for (final lang in [wanted, 'fr', 'en']) {
      for (final c in right) {
        if (c.lang == lang) return c;
      }
    }
    return right.first;
  }

  bool _sameName(String name, CatalogCard card) {
    final mine = _words(name);
    bool close(String other) {
      final theirs = _words(other);
      return mine.isNotEmpty && theirs.isNotEmpty && (mine.containsAll(theirs) || theirs.containsAll(mine));
    }

    final other = twin(card);
    if (close(card.name) || (other != null && close(other.name))) return true;
    return other == null &&
        card.lang == 'en' &&
        (_english[fold(name)]?.any((n) => fold(n) == fold(card.name)) ?? false);
  }

  /// Recherche par nom, illustrateur, extension ou numéro ; tous les mots doivent y être.
  /// Les cartes qui contiennent tous les mots cherchés (nom, extension, illustrateur ou
  /// numéro). Les noms exacts d'abord (« N » avant « Noctali »), puis les noms qui commencent
  /// par le premier mot entier, puis par ses premières lettres, puis le reste ; dans chaque
  /// groupe, l'ordre du catalogue.
  List<CatalogCard> search(String query, {Set<String> inLangs = const {'fr'}, int limit = 120}) {
    final words = fold(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return const [];
    final whole = words.join(' ');
    final tiers = [<CatalogCard>[], <CatalogCard>[], <CatalogCard>[], <CatalogCard>[]];
    for (final lang in inLangs) {
      for (final card in langs[lang]?.cards ?? const <CatalogCard>[]) {
        final name = fold(card.name);
        final all = '$name ${fold(card.set.fullName)} ${fold(illustratorOf(card.key) ?? '')}';
        final number = foldNumber(card.number);
        if (!words.every((w) => all.contains(w) || number == foldNumber(w))) continue;
        final tier = name == whole || name == words.first
            ? 0
            : name.startsWith('${words.first} ')
            ? 1
            : name.startsWith(words.first)
            ? 2
            : 3;
        tiers[tier].add(card);
      }
    }
    return tiers.expand((t) => t).take(limit).toList();
  }

  List<CatalogCard> byIllustrator(String illustrator, {required Set<String> inLangs}) {
    final wanted = fold(illustrator);
    final seen = <String>{};
    return [
      for (final lang in inLangs)
        for (final card in langs[lang]?.cards ?? const <CatalogCard>[])
          if (card.illustrator != null && fold(card.illustrator!) == wanted && seen.add(_art(card))) card,
    ];
  }

  /// FR et EN d'une même carte ne comptent qu'une fois.
  String _art(CatalogCard c) => _group(c.lang) == 'intl' ? c.id : c.key;

  List<String> get illustrators =>
      {for (final l in langs.values) ...l.illustrators}.toList()..sort((a, b) => fold(a).compareTo(fold(b)));
}

/// FR et EN partagent leurs identifiants.
String _group(String lang) => lang == 'fr' || lang == 'en' ? 'intl' : lang;

Set<String> _words(String s) => fold(s).split(' ').where((w) => w.isNotEmpty).toSet();

/// Le tableur et TCGdex n'écrivent pas tout pareil.
const _setAliases = {
  'platinum arceus': 'arceus',
  'platine arceus': 'arceus',
  'noir blanc tresors legendaires': 'legendary treasures',
  'hs indomptable': 'indomptable',
  'hs triomphe': 'triomphant',
  'hs dechainement': 'dechainement',
  'diamant perle duels au sommet': 'duels au sommets',
  'promo wizards': 'wizards black star promos',
  'promo sv': 'svp black star promos',
  '30e anniversaire': '30 anniversaire',
  'soleil lune zenith supreme': 'zenith supreme',
  'epee boublier': 'epee bouclier',
  'epee bouclier primo choc': 'primo choc',
};

String _setKey(String name) {
  final key = fold(name)
      .replaceAll(RegExp(r'\b(et|and|france|international)\b'), ' ')
      .replaceAll('promo mcdonald', 'collection mcdonald')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return _setAliases[key] ?? key;
}

/// Compare deux numéros de carte comme un humain : 9 avant 10, SM9 avant SM10, 56 avant 150.
int compareNumbers(String a, String b) {
  final digits = RegExp(r'\d+');
  final na = int.tryParse(digits.firstMatch(a)?.group(0) ?? '');
  final nb = int.tryParse(digits.firstMatch(b)?.group(0) ?? '');
  final prefix = a.replaceAll(digits, '').compareTo(b.replaceAll(digits, ''));
  if (prefix != 0) return prefix;
  if (na != null && nb != null && na != nb) return na.compareTo(nb);
  return a.compareTo(b);
}

/// Le numéro tel qu'imprimé sur la carte : « 73/111 » quand on connaît la taille officielle
/// de l'extension, sinon le numéro ou la référence notés.
String numberLabel(Item item, CatalogCard? card) {
  final number = item.number.isNotEmpty ? item.number : card?.number ?? '';
  final official = card?.set.official ?? 0;
  if (number.isEmpty) return item.ref;
  return official > 0 && RegExp(r'^\d+$').hasMatch(number) ? '$number/$official' : number;
}
