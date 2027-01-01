import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/files.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/main.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/shine.dart';

final smallCatalog = Catalog([
  LangCatalog.fromJson({
    'lang': 'fr',
    'sets': [
      ['xy11', 'Offensive Vapeur', 'xy', 'XY', '2016-08-03'],
      ['xyp', 'Promo XY', 'xy', 'XY', '2013-10-12'],
      ['A1', 'Pocket', 'tcgp', 'Pocket', '2024-10-30'],
    ],
    'illustrators': ['Tomokazu Komiya'],
    'rarities': ['Rare'],
    'cards': [
      [0, '50', 'Lugulabre', 0, 0, 1],
      [0, '51', 'Lampéroie', 0, -1, 0],
      [1, 'XY187', 'Celebi', 0, -1, 1],
      [2, '50', 'Lugulabre', 0, -1, 1],
    ],
    // La carte Pocket (rang 3) est écartée : son numéro ne doit pas glisser sur une autre.
    'dex': {
      '609': [0, 3],
      '608': [1],
      '251': [2],
    },
  }),
  LangCatalog.fromJson({
    'lang': 'en',
    'sets': [
      ['xy11', 'Steam Siege', 'xy', 'XY', '2016-08-03'],
      ['bw11', 'Legendary Treasures', 'bw', 'Black & White', '2013-11-06'],
    ],
    'illustrators': ['Tomokazu Komiya'],
    'rarities': <String>[],
    'cards': [
      [0, '50', 'Chandelure', 0, -1, 1],
      [0, '51', 'Lampent', 0, -1, 1],
      [1, '77', 'Chandelure', -1, -1, 1],
      [1, '78', 'Emolga', -1, -1, 1],
    ],
  }),
]);

class _FixedCatalog extends CatalogNotifier {
  new(this.fixed);

  final Catalog fixed;

  @override
  CatalogState build() => (catalog: fixed, busy: false, failed: false, updated: DateTime(2026, 12, 28));

  /// Le catalogue des tests ne se télécharge jamais.
  @override
  Future<void> refresh() async {}
}

/// Un téléphone de test : écran, fichiers à part, aucun réseau.
Future<ProviderContainer> open(
  WidgetTester tester,
  Library library, {
  Catalog? catalog,
  Widget? home,
  Size size = const Size(390, 844),
  double textScale = 1,
  MockClient? client,
  Stream<AccelerometerEvent>? tilt,
}) async {
  tester.view
    ..physicalSize = size * 2
    ..devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final dir = Directory.systemTemp.createTempSync('virtualbinder');
  addTearDown(() => dir.deleteSync(recursive: true));
  final container = ProviderContainer(
    overrides: [
      filesProvider.overrideWithValue(AppFiles(dir)),
      initialLibraryProvider.overrideWithValue(library),
      httpProvider.overrideWithValue(client ?? MockClient((_) async => http.Response('', 500))),
      networkPictureProvider.overrideWithValue((_, fallback) => fallback),
      tiltProvider.overrideWithValue(() => tilt ?? const Stream.empty()),
      catalogStateProvider.overrideWith(() => _FixedCatalog(catalog ?? smallCatalog)),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: home == null ? const VirtualBinderApp() : VirtualBinderApp(home: home),
    ),
  );
  await tester.pump();
  return container;
}

Future<void> loadFonts() async {
  final font = FontLoader('InstrumentSans')
    ..addFont(File('assets/fonts/InstrumentSans.ttf').readAsBytes().then(ByteData.sublistView));
  await font.load();
}

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
