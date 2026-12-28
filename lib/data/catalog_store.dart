import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:virtualbinder/domain/catalog.dart';

const catalogUrl = 'https://raw.githubusercontent.com/RBonilauri/virtualBinder/catalogue';

/// Le catalogue fabriqué chaque nuit, gardé sur le téléphone pour servir sans réseau.
class CatalogStore {
  const new(this.dir, this.client);

  final Directory dir;
  final http.Client client;

  File _file(String lang) => File('${dir.path}/$lang.json.gz');
  File get _meta => File('${dir.path}/meta.json');

  Future<Catalog> load() async {
    if (!dir.existsSync()) return Catalog.empty;
    final path = dir.path;
    return Isolate.run(() => _read(path));
  }

  static Catalog _read(String path) {
    final parts = <LangCatalog>[];
    for (final lang in sheetLang.keys) {
      final file = File('$path/$lang.json.gz');
      if (!file.existsSync()) continue;
      try {
        final json = jsonDecode(utf8.decode(gzip.decode(file.readAsBytesSync())));
        parts.add(LangCatalog.fromJson(json as Map<String, dynamic>));
      } on Object {
        // Un fichier abîmé sera téléchargé à nouveau.
        file.deleteSync();
      }
    }
    return Catalog(parts);
  }

  /// Date du catalogue présent, ou null.
  DateTime? get updated {
    if (!_meta.existsSync()) return null;
    try {
      return DateTime.tryParse((jsonDecode(_meta.readAsStringSync()) as Map<String, dynamic>)['updated'] as String);
    } on Object {
      return null;
    }
  }

  /// Télécharge les langues qui ont changé. Vrai s'il y a du nouveau.
  Future<bool> refresh() async {
    final meta = await _get('meta.json');
    final wanted = (jsonDecode(utf8.decode(meta)) as Map<String, dynamic>)['langs'] as Map<String, dynamic>;
    var changed = false;
    await dir.create(recursive: true);
    for (final MapEntry(key: lang, :value) in wanted.entries) {
      if (!sheetLang.containsKey(lang)) continue;
      final hash = (value as Map<String, dynamic>)['sha256'] as String;
      final file = _file(lang);
      if (file.existsSync() && _hash(await file.readAsBytes()) == hash) continue;
      final bytes = await _get('$lang.json.gz');
      if (_hash(bytes) != hash) throw const FormatException('Catalogue abîmé');
      final next = File('${file.path}.nouveau');
      await next.writeAsBytes(bytes, flush: true);
      await next.rename(file.path);
      changed = true;
    }
    await _meta.writeAsBytes(meta);
    return changed;
  }

  String _hash(List<int> zipped) => sha256.convert(gzip.decode(zipped)).toString();

  Future<List<int>> _get(String name) async {
    final response = await client.get(Uri.parse('$catalogUrl/$name')).timeout(const Duration(seconds: 40));
    if (response.statusCode != 200) throw http.ClientException('HTTP ${response.statusCode}');
    return response.bodyBytes;
  }
}
