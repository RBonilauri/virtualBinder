import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:virtualbinder/domain/library.dart';

/// Tendance Cardmarket d'une carte, relevée par TCGdex.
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

  /// Null quand Cardmarket ne donne pas de prix pour cette version-là.
  double? of(Item item) => switch (item.variant.toLowerCase()) {
    '' => normal ?? holo,
    'reverse' || 'holo' => holo,
    // Tampons, decks de championnat, cosmos… : le prix de la carte simple tromperait.
    _ => null,
  };

  Map<String, dynamic> toJson() => {'at': at.toIso8601String(), 'normal': normal, 'holo': holo};
}

class PriceStore {
  new(this.file, this.client, {DateTime Function()? now}) : _now = now ?? DateTime.now;

  final File file;
  final http.Client client;
  final DateTime Function() _now;
  static const maxAge = Duration(days: 7);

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

  Future<MarketPrice> fetch(String key) async {
    final cut = key.indexOf(':');
    // Cardmarket ne sépare pas les langues : FR et EN ont le même prix.
    final lang = key.startsWith('fr:') ? 'en' : key.substring(0, cut);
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
