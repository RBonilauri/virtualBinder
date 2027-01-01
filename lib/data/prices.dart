import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:virtualbinder/data/catalog_store.dart';
import 'package:virtualbinder/domain/library.dart';

/// Prix Cardmarket d'une carte : relevé de la nuit (médiane des chiffres Cardmarket), ou tendance TCGdex à défaut.
class MarketPrice {
  const new({required this.at, this.normal, this.holo});

  factory fromJson(Map<String, dynamic> j) => MarketPrice(
    at: DateTime.parse(j['at'] as String),
    normal: (j['normal'] as num?)?.toDouble(),
    holo: (j['holo'] as num?)?.toDouble(),
  );

  final DateTime at;
  final double? normal;

  /// Prix de la version brillante : la reverse, quand la carte normale ne l'est pas.
  final double? holo;

  /// Null quand Cardmarket ne donne pas de prix pour cette version-là. Règles de Pickles :
  /// - normale et holo : le prix de la page de la carte (une holo rare est holo d'office) ;
  /// - reverse, tampon et 1re édition : le prix « reverse », une option de la même page ;
  /// - Ball, cosmos et le reste : une page Cardmarket à part, pas encore relevée.
  double? of(Item item) => switch (versionKind(item.variant)) {
    VersionKind.normal => normal ?? holo,
    VersionKind.reverse => holo,
    VersionKind.other => null,
  };

  /// Faux quand on ne connaît aucun prix pour la carte, quelle que soit la version.
  bool get known => normal != null || holo != null;

  Map<String, dynamic> toJson() => {'at': at.toIso8601String(), 'normal': normal, 'holo': holo};
}

enum VersionKind { normal, reverse, other }

/// Où chercher le prix d'une version, d'après ce qu'on en a écrit sur la carte.
VersionKind versionKind(String variant) {
  final v = variant.toLowerCase().trim();
  if (v.isEmpty || v == 'normale' || v == 'holo') return VersionKind.normal;
  if (v.contains('ball') || v.contains('cosmos')) return VersionKind.other;
  if (v.contains('reverse') ||
      v.contains('stamp') ||
      v.contains('tampon') ||
      RegExp(r'(^|\s)(1e|1re|1ère|1st|first|première)(\s|$)').hasMatch(v)) {
    return VersionKind.reverse;
  }
  return VersionKind.other;
}

/// Part de la tendance Cardmarket retenue selon l'état. La tendance suit surtout
/// des cartes NM : une carte plus abîmée se vend moins cher.
const conditionShare = {'MT': 1.0, 'NM': 1.0, 'EX': .85, 'GD': .7, 'LP': .6, 'PL': .45, 'PO': .3};

/// Ce que vaut un exemplaire de [item] d'après Cardmarket, son état compris. Null sans prix
/// Cardmarket. Un état non noté compte comme NM.
double? marketValueOf(Item item, MarketPrice? price) {
  if (item.isObject) return null;
  final base = price?.of(item);
  if (base == null) return null;
  return base * (conditionShare[item.condition] ?? 1);
}

/// Ce que vaut aujourd'hui un exemplaire de [item] : le prix Cardmarket, ou à défaut le prix
/// payé. Règle de Pickles : une carte obscure (promo chinoise, indonésienne…) se revend au
/// moins ce qu'elle a coûté. Null sans l'un ni l'autre.
double? valueOf(Item item, MarketPrice? price) => marketValueOf(item, price) ?? (item.isObject ? null : item.price);

/// Vrai quand la valeur de [item] n'est que son prix payé, faute de prix Cardmarket.
bool isEstimate(Item item, MarketPrice? price) =>
    !item.isObject && marketValueOf(item, price) == null && item.price != null;

class PriceStore {
  new(this.file, this.client, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final File file;
  final http.Client client;
  final DateTime Function() _now;
  static const maxAge = Duration(days: 1);

  Future<Map<String, MarketPrice>> load() async {
    if (!file.existsSync()) return {};
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return json.map((k, v) => MapEntry(k, MarketPrice.fromJson(v as Map<String, dynamic>)));
    } on Object {
      return {};
    }
  }

  Future<void> save(Map<String, MarketPrice> prices) async {
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(prices.map((k, v) => MapEntry(k, v.toJson()))));
  }

  bool isFresh(MarketPrice? price) => price != null && _now().difference(price.at) < maxAge;

  /// Le relevé Cardmarket de la nuit, lu une fois par jour : {id TCGdex: [normale, reverse]}.
  Future<Map<String, List<double?>>>? _guide;
  DateTime? _guideAt;

  Future<Map<String, List<double?>>> _nightly() {
    if (_guide == null || _guideAt == null || _now().difference(_guideAt!) >= maxAge) {
      _guideAt = _now();
      _guide = _readGuide();
    }
    return _guide!;
  }

  Future<Map<String, List<double?>>> _readGuide() async {
    try {
      final response = await client.get(Uri.parse('$catalogUrl/prix.json.gz')).timeout(const Duration(seconds: 40));
      if (response.statusCode != 200) return const {};
      final json = jsonDecode(utf8.decode(gzip.decode(response.bodyBytes))) as Map<String, dynamic>;
      double? number(Object? v) => v is num && v > 0 ? v.toDouble() : null;
      return {
        for (final MapEntry(:key, :value) in (json['prices'] as Map<String, dynamic>).entries)
          key: [for (final v in value as List) number(v)],
      };
    } on Object {
      // Sans relevé, on demande carte par carte à TCGdex, comme avant.
      return const {};
    }
  }

  /// Le prix d'une carte : celui du relevé Cardmarket de la nuit quand il la connaît,
  /// sinon celui que TCGdex donne pour la carte.
  Future<MarketPrice> fetch(String key) async {
    final cut = key.indexOf(':');
    // Cardmarket ne sépare pas les langues : FR et EN ont le même prix.
    final lang = key.startsWith('fr:') ? 'en' : key.substring(0, cut);
    // Un produit scellé : seul le relevé de la nuit le connaît.
    if (lang == 'cm') {
      final row = (await _nightly())[key];
      return MarketPrice(at: _now(), normal: row?.first);
    }
    if (lang == 'en') {
      final row = (await _nightly())[key.substring(cut + 1)];
      if (row != null && row.length == 2) return MarketPrice(at: _now(), normal: row[0], holo: row[1]);
    }
    final id = Uri.encodeComponent(key.substring(cut + 1));
    final response = await client
        .get(Uri.parse('https://api.tcgdex.net/v2/$lang/cards/$id'))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}');
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    final pricing = json is Map<String, dynamic> ? json['pricing'] : null;
    final market = pricing is Map<String, dynamic> ? pricing['cardmarket'] : null;
    double? read(String field) {
      final value = market is Map<String, dynamic> ? market[field] : null;
      return value is num && value > 0 ? value.toDouble() : null;
    }

    return MarketPrice(at: _now(), normal: read('trend'), holo: read('trend-holo'));
  }
}
