import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:virtualbinder/data/catalog_store.dart';
import 'package:virtualbinder/data/files.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/data/updater.dart';
import 'package:virtualbinder/data/xlsx.dart';
import 'package:virtualbinder/domain/library.dart';

void main() {
  late Directory dir;
  late AppFiles files;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('vb');
    files = AppFiles(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  const one = Item(id: '1', personId: 'moi', name: 'Une');
  final library = Library.empty().putItem(one);

  test('enregistre et relit', () async {
    expect((await files.load()).items, isEmpty);
    await files.save(library);
    expect((await files.load()).items.single.name, 'Une');
  });

  test('des écritures rapprochées gardent la dernière', () async {
    await Future.wait([for (var i = 0; i < 20; i++) files.save(Library.empty().putItem(one.copyWith(name: 'n$i')))]);
    expect((await files.load()).items.single.name, 'n19');
  });

  test('fichier abîmé : la copie précédente, jamais une collection vide', () async {
    await files.save(library);
    await files.save(library.putItem(one.copyWith(name: 'Deux')));
    File('${dir.path}/collection.json').writeAsStringSync('{"app":"virtual');
    expect((await files.load()).items.single.name, 'Une');
    File('${dir.path}/collection.precedente.json').writeAsStringSync('');
    await expectLater(files.load(), throwsFormatException);
  });

  test('revenir en arrière', () async {
    expect(files.hasUndo, false);
    await files.keepUndo(library);
    expect((await files.readUndo()).items.single.name, 'Une');
    await files.dropUndo();
    expect(files.hasUndo, false);
  });

  test('sauvegarde et restauration avec photo', () async {
    final photo = File('${dir.path}/p')..writeAsBytesSync([1, 2, 3]);
    await files.setPhoto('1', photo);
    final back = AppFiles.readBackup(await files.backup(library));
    expect(back.library.items.single.id, '1');
    expect(back.photos['1'], [1, 2, 3]);
    expect(() => AppFiles.readBackup(Uint8List.fromList([1, 2])), throwsFormatException);
  });

  test('un tableur Excel', () {
    ArchiveFile part(String name, String text) {
      final bytes = utf8.encode(text);
      return ArchiveFile(name, bytes.length, bytes);
    }

    final zip = Archive()
      ..addFile(
        part(
          'xl/workbook.xml',
          '<workbook xmlns:r="r"><sheets><sheet name="A" r:id="r1"/><sheet name="B" state="hidden" r:id="r2"/></sheets></workbook>',
        ),
      )
      ..addFile(
        part(
          'xl/_rels/workbook.xml.rels',
          '<Relationships><Relationship Id="r1" Target="worksheets/sheet1.xml"/><Relationship Id="r2" Target="/xl/worksheets/sheet2.xml"/></Relationships>',
        ),
      )
      ..addFile(
        part(
          'xl/sharedStrings.xml',
          '<sst><si><t>Nom</t></si><si><r><t>Lu</t></r><r><t>gu</t></r><rPh><t>x</t></rPh></si></sst>',
        ),
      )
      ..addFile(
        part(
          'xl/worksheets/sheet1.xml',
          '<worksheet><sheetData><row><c r="A1" t="s"><v>0</v></c><c r="C1" t="s"><v>1</v></c></row>'
              '<row><c r="B2"><v>0.45</v></c><c r="AA2" t="inlineStr"><is><t>loin</t></is></c></row></sheetData></worksheet>',
        ),
      )
      ..addFile(part('xl/worksheets/sheet2.xml', '<worksheet><sheetData/></worksheet>'));
    final tabs = readXlsx(Uint8List.fromList(ZipEncoder().encode(zip)));
    expect(tabs.map((t) => (t.name, t.hidden)), [('A', false), ('B', true)]);
    expect(tabs.first.rows.first, ['Nom', '', 'Lugu']);
    expect((tabs.first.rows[1][1], tabs.first.rows[1][26]), ('0.45', 'loin'));
    expect(() => readXlsx(Uint8List.fromList(utf8.encode('pas un zip'))), throwsFormatException);
  });

  test('catalogue : télécharge, vérifie, ne retélécharge pas', () async {
    final raw = utf8.encode(
      jsonEncode({
        'lang': 'fr',
        'sets': [
          ['s', 'Set', 'x', 'X', ''],
        ],
        'illustrators': <String>[],
        'rarities': <String>[],
        'cards': [
          [0, '1', 'Une', -1, -1, 0],
        ],
      }),
    );
    var hash = sha256.convert(raw).toString();
    final asked = <String>[];
    final store = CatalogStore(
      files.catalog,
      MockClient((request) async {
        final name = request.url.pathSegments.last;
        asked.add(name);
        return name == 'meta.json'
            ? http.Response(
                jsonEncode({
                  'updated': '2026-12-28T02:00:00Z',
                  'langs': {
                    'fr': {'sha256': hash},
                  },
                }),
                200,
              )
            : http.Response.bytes(gzip.encode(raw), 200);
      }),
    );
    expect((await store.load()).isEmpty, true);
    expect(await store.refresh(), true);
    expect((await store.load()).size, 1);
    expect(store.updated, DateTime.utc(2026, 12, 28, 2));
    expect(await store.refresh(), false);
    expect(asked, ['meta.json', 'fr.json.gz', 'meta.json']);
    hash = 'autre';
    await expectLater(store.refresh(), throwsFormatException);
    expect((await store.load()).size, 1);
  });

  test('prix : la version compte', () async {
    final store = PriceStore(
      files.prices,
      MockClient((request) async {
        // Pas de relevé de la nuit : on demande à TCGdex.
        if (request.url.path.endsWith('prix.json.gz')) return http.Response('', 404);
        expect(request.url.path, '/v2/en/cards/xy11-50');
        return http.Response(
          jsonEncode({
            'pricing': {
              'cardmarket': {'trend': 1.2, 'trend-holo': 3},
            },
          }),
          200,
        );
      }),
      now: () => DateTime(2026, 12, 28),
    );
    final price = await store.fetch('fr:xy11-50');
    expect(price.of(one), 1.2);
    expect(price.of(one.copyWith(variant: 'Reverse')), 3);
    expect(price.of(one.copyWith(variant: 'Holo')), 1.2);
    expect(price.of(one.copyWith(variant: 'Holo stamp')), 3);
    expect(price.of(one.copyWith(variant: '1e edition')), 3);
    expect(price.of(one.copyWith(variant: 'Master ball')), null);
    expect(price.of(one.copyWith(variant: 'Cosmos')), null);
    await store.save({'fr:xy11-50': price});
    expect(store.isFresh((await store.load())['fr:xy11-50']), true);
    expect(store.isFresh(MarketPrice(at: DateTime(2026, 12))), false);
  });

  test('prix : le relevé de la nuit passe avant TCGdex', () async {
    final asked = <String>[];
    final guide = gzip.encode(
      utf8.encode(
        jsonEncode({
          'date': '2026-12-31',
          'prices': {
            'xy9-115': [230.34, 26.1],
          },
        }),
      ),
    );
    final store = PriceStore(
      files.prices,
      MockClient((request) async {
        asked.add(request.url.path);
        if (request.url.path.endsWith('prix.json.gz')) return http.Response.bytes(guide, 200);
        return http.Response(
          jsonEncode({
            'pricing': {'cardmarket': null},
          }),
          200,
        );
      }),
      now: () => DateTime(2026, 12, 31),
    );
    expect((await store.fetch('fr:xy9-115')).of(one), 230.34);
    expect((await store.fetch('en:xy9-115')).of(one.copyWith(variant: 'Reverse')), 26.1);
    // Le relevé n'est lu qu'une fois ; une carte qu'il ne connaît pas va chez TCGdex.
    final missing = await store.fetch('fr:xy9-27');
    expect(missing.known, false);
    // Un produit scellé ne se cherche que dans le relevé.
    expect((await store.fetch('cm:9')).known, false);
    expect(asked.where((p) => p.contains('/cards/')).length, 1);
    expect(asked.where((p) => p.endsWith('prix.json.gz')).length, 1);
    expect(asked.last, '/v2/en/cards/xy9-27');
  });

  test('release GitHub', () {
    final json = {
      'tag_name': 'v1.2.0-34',
      'assets': [
        {'name': 'virtualbinder.apk', 'browser_download_url': 'https://x/a.apk', 'digest': 'sha256:abc'},
      ],
    };
    final release = AppRelease.parse(jsonEncode(json))!;
    expect((release.build, release.version, release.sha256), (34, '1.2.0', 'abc'));
    expect(AppRelease.parse(jsonEncode({...json, 'tag_name': 'autre'})), null);
    expect(AppRelease.parse('{}'), null);
  });
}
