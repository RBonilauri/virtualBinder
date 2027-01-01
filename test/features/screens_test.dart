import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/features/add_screen.dart';
import 'package:virtualbinder/features/artist_screen.dart';
import 'package:virtualbinder/features/binder_screen.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/options_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/features/stats_screen.dart';
import 'package:virtualbinder/features/wanted_screen.dart';
import 'package:virtualbinder/widgets/pocket.dart';
import 'package:virtualbinder/widgets/shine.dart';

import 'harness.dart';

Library sample() => const Library(
  people: [
    Person(id: 'moi', name: 'Moi'),
    Person(id: 'x', name: 'Mon frère'),
  ],
  binders: [
    Binder(id: 'a', personId: 'moi', name: 'Komiya', illustrator: 'Tomokazu Komiya'),
    Binder(id: 'b', personId: 'moi', name: 'Lugulabre', color: 6),
    Binder(id: 'c', personId: 'x', name: 'Turbo', color: 5),
  ],
  items: [
    Item(
      id: '1',
      personId: 'moi',
      name: 'Lugulabre',
      binderIds: ['a', 'b'],
      setName: 'XY Offensive Vapeur',
      number: '50',
      ref: 'STS 50',
      catalogId: 'fr:xy11-50',
      language: 'FR',
      variant: 'Reverse',
      condition: 'NM',
      price: 0.45,
    ),
    Item(
      id: '2',
      personId: 'moi',
      name: 'Lugulabre',
      binderIds: ['a'],
      status: Status.wanted,
      setName: 'XY Offensive Vapeur',
      number: '50',
      ref: 'STS 50',
      catalogId: 'fr:xy11-50',
      note: 'Bonus',
    ),
    Item(id: '3', personId: 'moi', name: 'Lombre', binderIds: ['a'], status: Status.basket, price: 25),
    Item(id: '4', personId: 'moi', name: 'Carte postale 2002', binderIds: ['a'], objectType: 'carte postale'),
    Item(id: '5', personId: 'x', name: 'Rattatac', binderIds: ['c'], price: 2.5),
  ],
);

void main() {
  setUpAll(loadFonts);

  testWidgets('étagère vide : on propose d’importer', (tester) async {
    await open(tester, Library.empty());
    expect(find.text('Importer mon tableur'), findsOneWidget);
    expect(find.text('Ajouter une carte'), findsNothing);
  });

  testWidgets('chacun sa collection et ses comptes', (tester) async {
    await open(tester, sample());
    expect(find.text('Komiya'), findsOneWidget);
    expect(find.text('1\nsur 3'), findsOneWidget);
    // Sans prix Cardmarket, la revente vaut le prix payé.
    expect(find.text('0,45\u00A0€'), findsNWidgets(2));
    await tapOn(tester, find.text('Mon frère'));
    expect(find.text('Komiya'), findsNothing);
    expect(find.text('Turbo'), findsOneWidget);
    // Sans prix Cardmarket, la revente vaut le prix payé.
    expect(find.text('2,50\u00A0€'), findsNWidgets(2));
  });

  testWidgets('une carte sans classeur est en vrac', (tester) async {
    final library = sample();
    const pull = Item(id: '9', personId: 'moi', name: 'Dracaufeu ex', price: 12, quantity: 2);
    final app = await open(
      tester,
      Library(people: library.people, binders: library.binders, items: [...library.items, pull]),
    );
    // Elle ne compte pas dans la collection.
    // Sans prix Cardmarket, la revente vaut le prix payé.
    expect(find.text('0,45\u00A0€'), findsNWidgets(2));
    expect(find.text('Dracaufeu ex'), findsNothing);
    await tapOn(tester, find.text('Vrac').last);
    expect(find.text('Dracaufeu ex'), findsOneWidget);
    expect(find.text('Komiya'), findsNothing);
    // Les doubles comptent dans le nombre de cartes et dans l'achat.
    expect(find.text('2'), findsWidgets);
    expect(find.text('cartes'), findsOneWidget);
    // Sans prix Cardmarket, la revente vaut le prix payé.
    expect(find.text('24\u00A0€'), findsNWidgets(2));
    expect(find.text('Moi · Vrac'), findsOneWidget);
    // Mêmes tris que dans un classeur.
    await tapOn(tester, find.byTooltip('Trier'));
    expect(find.text('Par date de sortie'), findsWidgets);
    await tapOn(tester, find.text('Par nom').last);
    expect(find.text('Par nom'), findsOneWidget);
    // Lui donner un classeur la fait passer dans la collection.
    app.read(libraryProvider.notifier).putItem(pull.copyWith(binderIds: ['b']));
    await tester.pumpAndSettle();
    expect(find.text('Dracaufeu ex'), findsNothing);
    await tapOn(tester, find.text('Collection'));
    // Sans prix Cardmarket, la revente vaut le prix payé.
    expect(find.text('24,45\u00A0€'), findsNWidgets(2));
    expect(find.text('Moi · Collection'), findsOneWidget);
  });

  testWidgets('un onglet à soi : créé, rempli, et ses propres chiffres', (tester) async {
    final app = await open(tester, sample());
    await tapOn(tester, find.byTooltip('Nouvel onglet'));
    await tester.enterText(find.byType(TextField), 'À vendre');
    await tapOn(tester, find.text('Créer'));
    final list = app.read(libraryProvider).lists.single;
    expect(list.name, 'À vendre');
    expect(find.text('Moi · À vendre'), findsOneWidget);
    expect(find.textContaining('Aucune carte dans « À vendre »'), findsOneWidget);
    // Une carte de classeur peut aussi être dans l'onglet.
    app.read(libraryProvider.notifier).putItem(app.read(libraryProvider).item('1')!.copyWith(listIds: [list.id]));
    await tester.pumpAndSettle();
    expect(find.text('Lugulabre'), findsOneWidget);
    // Sans prix Cardmarket, la revente vaut le prix payé.
    expect(find.text('0,45\u00A0€'), findsNWidgets(2));
    // Une carte sans classeur rangée dans un onglet à soi n'est plus « hors collection ».
    app.read(libraryProvider.notifier).putItem(Item(id: '8', personId: 'moi', name: 'Zoroark', listIds: [list.id]));
    await tapOn(tester, find.text('Vrac'));
    expect(find.text('Zoroark'), findsNothing);
    await tapOn(tester, find.text('À vendre').last);
    expect(find.text('Zoroark'), findsOneWidget);
    await tapOn(tester, find.text('Collection'));
    expect(find.text('Komiya'), findsOneWidget);
  });

  testWidgets('un onglet-collection a ses propres classeurs', (tester) async {
    final base = sample();
    final library = base
        .putList(const CardList(id: 'ry', personId: 'moi', name: 'RY', shelf: true))
        .putBinder(const Binder(id: 'partage', personId: 'moi', name: 'Partagé', listId: 'ry'))
        .putItem(const Item(id: '7', personId: 'moi', name: 'Zoroark', binderIds: ['partage'], price: 5));
    await open(tester, library);
    // « Collection » ne montre pas le classeur de l'onglet RY.
    expect(find.text('Komiya'), findsOneWidget);
    expect(find.text('Partagé'), findsNothing);
    await tapOn(tester, find.text('RY'));
    expect(find.text('Partagé'), findsOneWidget);
    expect(find.text('Komiya'), findsNothing);
    expect(find.text('5\u00A0€'), findsNWidgets(2));
    // Une carte rangée dans un classeur d'onglet n'est pas hors collection.
    await tapOn(tester, find.text('Vrac'));
    expect(find.text('Zoroark'), findsNothing);
  });

  testWidgets('le scellé : ajouté, compté à part, estimé au prix payé', (tester) async {
    final app = await open(tester, sample());
    await tapOn(tester, find.text('Scellé'));
    expect(find.textContaining('Ici vont tes produits scellés'), findsOneWidget);
    await tapOn(tester, find.text('Ajouter un produit'));
    await tapOn(tester, find.text('Enregistrer'));
    expect(find.text('Choisis le genre de produit'), findsOneWidget);
    await tapOn(tester, find.text('ETB'));
    await tester.enterText(find.widgetWithText(TextField, 'Prix payé par produit, en euros (facultatif)'), '55');
    await tapOn(tester, find.byTooltip('Un de plus'));
    await tester.ensureVisible(find.text('Enregistrer'));
    await tapOn(tester, find.text('Enregistrer'));
    final etb = app.read(libraryProvider).items.singleWhere((i) => i.isSealed);
    expect((etb.sealed, etb.quantity, etb.price, etb.name), ('ETB', 2, 55.0, 'ETB'));
    // Deux produits, 110 € à l'achat, et autant à la revente faute de prix Cardmarket.
    expect(find.text('produits'), findsOneWidget);
    expect(find.text('110\u00A0€'), findsNWidgets(2));
    // Le scellé ne compte ni dans la collection ni dans le vrac.
    await tapOn(tester, find.text('Vrac'));
    expect(find.text('ETB'), findsNothing);
  });

  testWidgets('l’en-tête d’un classeur dit ce que coûteraient les cartes cherchées', (tester) async {
    // Dans Komiya, une seule cherchée (Lugulabre 50), sans prix Cardmarket ici.
    await open(tester, sample(), home: const BinderScreen(binderId: 'a'));
    expect(find.text('cherchées : prix inconnu'), findsOneWidget);
    // Sans carte cherchée, rien.
    await open(tester, sample(), home: const BinderScreen(binderId: 'b'));
    expect(find.textContaining('cherchées'), findsNothing);
  });

  testWidgets('l’entonnoir filtre les cartes d’un classeur et du vrac', (tester) async {
    await open(tester, sample(), home: const BinderScreen(binderId: 'a'));
    await tapOn(tester, find.byTooltip('Filtrer'));
    await tester.enterText(find.widgetWithText(TextField, 'Nom, extension, numéro ou illustrateur'), 'lombre');
    await tester.pumpAndSettle();
    await tapOn(tester, find.text('Voir 1 carte'));
    expect(find.text('Filtre : 1 sur 3'), findsOneWidget);
    expect(find.byTooltip('Filtrer (1 choix)'), findsOneWidget);
    await tapOn(tester, find.text('Effacer le filtre'));
    expect(find.textContaining('Filtre :'), findsNothing);
  });

  testWidgets('dans le vrac, l’entonnoir est juste à gauche de la mosaïque', (tester) async {
    final loose = sample().copyWith(
      items: [
        ...sample().items,
        const Item(id: '9', personId: 'moi', name: 'Mewtwo', setName: '151', quantity: 2),
        const Item(id: '10', personId: 'moi', name: 'Pikachu', setName: '151'),
      ],
    );
    await open(tester, loose);
    await tapOn(tester, find.text('Vrac'));
    final funnel = tester.getCenter(find.byTooltip('Filtrer'));
    final grid = tester.getCenter(
      find.byWidgetPredicate(
        (w) => w is IconButton && (w.tooltip == 'Cartes plus grandes' || w.tooltip == 'Plus de cartes par ligne'),
      ),
    );
    expect(funnel.dx, lessThan(grid.dx));
    await tapOn(tester, find.byTooltip('Filtrer'));
    await tapOn(tester, find.text('Seulement les doubles'));
    await tapOn(tester, find.text('Voir 1 carte'));
    expect(find.text('Filtre : 1 sur 2'), findsOneWidget);
  });

  testWidgets('le scellé se cherche sur Cardmarket, même hors extension et en français', (tester) async {
    final published = gzip.encode(
      utf8.encode(
        jsonEncode({
          'date': '2027-01-01',
          'sets': {
            '': [
              [7, 'Chandelure ex Premium Collection', 'Box Set'],
            ],
            'xy11': [
              [8, 'Steam Siege Elite Trainer Box', 'Elite Trainer Boxes'],
              [9, 'Steam Siege Booster', 'Booster'],
            ],
          },
        }),
      ),
    );
    final app = await open(
      tester,
      sample(),
      client: MockClient(
        (request) async =>
            request.url.path.endsWith('scelle.json.gz') ? http.Response.bytes(published, 200) : http.Response('', 404),
      ),
    );
    await tester.runAsync(() => app.read(sealedCatalogProvider.notifier).load());
    await tapOn(tester, find.text('Scellé'));
    Future<Item> add(String query, String product) async {
      await tapOn(tester, find.text('Ajouter un produit'));
      await tester.enterText(find.widgetWithText(TextField, 'Chercher sur Cardmarket'), query);
      await tester.pumpAndSettle();
      await tapOn(tester, find.text(product));
      await tester.ensureVisible(find.text('Enregistrer'));
      await tapOn(tester, find.text('Enregistrer'));
      return app.read(libraryProvider).items.lastWhere((i) => i.isSealed);
    }

    // « Lugulabre » trouve Chandelure grâce aux cartes du catalogue.
    final box = await add('lugulabre', 'Chandelure ex Premium Collection');
    expect(
      (box.sealed, box.catalogId, box.name, box.setName),
      ('Collection', 'cm:7', 'Chandelure ex Premium Collection', ''),
    );
    final etb = await add('etb offensive vapeur', 'Steam Siege Elite Trainer Box');
    expect((etb.sealed, etb.catalogId, etb.setName), ('ETB', 'cm:8', 'Offensive Vapeur'));
  });

  testWidgets('les rangées prennent toute la largeur sans couper de mot, même en grand texte', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, sample());
    double height(String label) => tester.getSize(find.text(label)).height;
    double width(String label) =>
        tester.getSize(find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first).width;
    // Chaque texte tient sur une ligne, dans un bouton plus large que lui.
    for (final (label, oneLine) in [
      ('Collection', 'Vrac'),
      ('Scellé', 'Vrac'),
      ('Mon frère', 'Moi'),
      ('Tout', 'Moi'),
    ]) {
      expect(height(label), closeTo(height(oneLine), 1), reason: label);
      expect(width(label), greaterThan(tester.getSize(find.text(label)).width + 20), reason: label);
    }
    // Un texte plus long, un bouton plus large.
    expect(width('Collection'), greaterThan(width('Vrac')));
  });

  testWidgets('la pastille Tout additionne les propriétaires', (tester) async {
    await open(tester, sample());
    await tapOn(tester, find.text('Tout'));
    expect(find.text('Komiya'), findsOneWidget);
    expect(find.text('Turbo'), findsOneWidget);
    expect(find.text('2,95\u00A0€'), findsNWidgets(2));
    expect(find.byTooltip('Nouvel onglet'), findsNothing);
  });

  testWidgets('filtrer ce qui manque dans un classeur', (tester) async {
    await open(tester, sample(), home: const BinderScreen(binderId: 'a'));
    expect(find.text('Lombre'), findsOneWidget);
    await tapOn(tester, find.text('Manquantes'));
    expect(find.text('Lombre'), findsNothing);
    expect(find.textContaining(RegExp(r'cherchée$')), findsOneWidget);
  });

  testWidgets('un classeur se range par date de sortie, la plus ancienne d’abord', (tester) async {
    const library = Library(
      people: [Person(id: 'moi', name: 'Moi')],
      binders: [Binder(id: 'a', personId: 'moi', name: 'Komiya')],
      items: [
        Item(id: '1', personId: 'moi', name: 'Lugulabre', binderIds: ['a'], catalogId: 'fr:xy11-50'),
        Item(id: '2', personId: 'moi', name: 'Sans date', binderIds: ['a']),
        Item(id: '3', personId: 'moi', name: 'Celebi', binderIds: ['a'], catalogId: 'fr:xyp-XY187'),
      ],
    );
    await open(tester, library, home: const BinderScreen(binderId: 'a'));
    double x(String name) => tester.getTopLeft(find.text(name)).dx;
    expect(x('Celebi') < x('Lugulabre') && x('Lugulabre') < x('Sans date'), isTrue);
  });

  testWidgets('une carte obscure vaut son prix payé, sans écart inventé', (tester) async {
    const library = Library(
      people: [Person(id: 'moi', name: 'Moi')],
      items: [Item(id: '1', personId: 'moi', name: 'Promo chinoise', price: 8)],
    );
    await open(tester, library, home: const CardScreen(itemId: '1'));
    expect(find.text('8\u00A0€'), findsNWidgets(2));
    expect(find.text('Sans prix Cardmarket : valeur estimée au prix payé'), findsOneWidget);
    expect(find.textContaining('depuis l’achat'), findsNothing);
  });

  testWidgets('trier un classeur par rareté, les plus rares d’abord', (tester) async {
    const library = Library(
      people: [Person(id: 'moi', name: 'Moi')],
      binders: [Binder(id: 'a', personId: 'moi', name: 'Komiya')],
      items: [
        Item(id: '1', personId: 'moi', name: 'Commune', binderIds: ['a'], rarity: 'C'),
        Item(id: '2', personId: 'moi', name: 'Spéciale', binderIds: ['a'], rarity: 'SIR'),
        Item(id: '3', personId: 'moi', name: 'Rare', binderIds: ['a'], rarity: 'R'),
      ],
    );
    await open(tester, library, home: const BinderScreen(binderId: 'a'));
    await tapOn(tester, find.byTooltip('Trier'));
    await tapOn(tester, find.text('Les plus rares'));
    double x(String name) => tester.getTopLeft(find.text(name)).dx;
    expect(x('Spéciale') < x('Rare') && x('Rare') < x('Commune'), isTrue);
  });

  testWidgets('la fiche signale la version qui manque et la met au panier', (tester) async {
    final app = await open(tester, sample(), home: const CardScreen(itemId: '1'));
    await tester.pumpAndSettle();
    expect(find.text('Rangée dans 2 classeurs'), findsOneWidget);
    expect(find.text('La version normale te manque encore'), findsOneWidget);
    await tapOn(tester, find.widgetWithText(FilledButton, 'Au panier'));
    expect(app.read(libraryProvider).item('2')!.status, Status.basket);
  });

  testWidgets('ajouter une carte attendue remplit sa pochette', (tester) async {
    final app = await open(
      tester,
      sample(),
      home: const AddScreen(personId: 'moi', binderId: 'b'),
    );
    await tester.enterText(find.byType(TextField), 'lugulabre 50');
    await tester.pump(const Duration(milliseconds: 300));
    // La carte de l'app Pocket ne sort pas.
    expect(find.byType(CatalogRow), findsOneWidget);
    await tapOn(tester, find.byType(CatalogRow));
    await tapOn(tester, find.text('Un ami'));
    await tester.enterText(find.widgetWithText(TextField, 'Son prénom'), 'Léa');
    await tester.enterText(find.widgetWithText(TextField, 'Prix payé'), '3,20');
    await tapOn(tester, find.text('Ranger dans le classeur'));
    final library = app.read(libraryProvider);
    expect(library.items.length, 5);
    final card = library.item('2')!;
    expect((card.status, card.price, card.originLabel), (Status.owned, 3.2, 'Collec de Léa'));
    expect(card.binderIds, ['a', 'b']);
    expect((card.ref, card.note), ('STS 50', 'Bonus'));
  });

  testWidgets('la fiche donne toutes les informations de la carte', (tester) async {
    await open(tester, sample(), home: const CardScreen(itemId: '1'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Classeurs'), 300);
    for (final label in ['Extension', 'Sortie', 'Numéro', 'Illustrateur', 'Langue', 'Version', 'État', 'Classeurs']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Tomokazu Komiya'), findsOneWidget);
    expect(find.text('3 août 2016'), findsOneWidget);
    expect(find.text('Komiya, Lugulabre'), findsOneWidget);
  });

  testWidgets('un gros classeur est plus large qu’un petit sur l’étagère', (tester) async {
    final library = Library(
      people: const [Person(id: 'moi', name: 'Moi')],
      binders: const [
        Binder(id: 'g', personId: 'moi', name: 'Gros'),
        Binder(id: 'p', personId: 'moi', name: 'Petit'),
      ],
      items: [
        for (var i = 0; i < 60; i++) Item(id: 'g$i', personId: 'moi', name: 'Carte $i', binderIds: const ['g']),
        const Item(id: 'p0', personId: 'moi', name: 'Seule', binderIds: ['p']),
      ],
    );
    await open(tester, library);
    await tester.pumpAndSettle();
    double width(String name) =>
        tester.getSize(find.ancestor(of: find.text(name), matching: find.byType(BinderSpine))).width;
    // Plus large, mais la place libre de la rangée est partagée à parts égales.
    expect(width('Gros'), greaterThan(width('Petit')));
    expect(width('Gros'), lessThan(width('Petit') * 1.21));
  });

  testWidgets('les cartes peuvent passer sur deux colonnes, et le choix est gardé', (tester) async {
    final app = await open(tester, sample(), home: const BinderScreen(binderId: 'a'));
    await tester.pumpAndSettle();
    final before = tester.getSize(find.byType(Pocket).first).width;
    await tester.tap(find.byTooltip('Cartes plus grandes'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Pocket).first).width, greaterThan(before * 1.4));
    expect(app.read(columnsProvider), 2);
    expect(app.read(filesProvider).settings.readAsStringSync(), contains('2'));
  });

  testWidgets('la reverse brille sur la fiche et suit l’inclinaison', (tester) async {
    final tilt = StreamController<AccelerometerEvent>();
    addTearDown(tilt.close);
    await open(
      tester,
      sample(),
      home: const CardScreen(itemId: '1'),
      tilt: tilt.stream,
    );
    await tester.pumpAndSettle();
    ShineLayer layer() => tester.widget<ShineLayer>(find.byType(ShineLayer));
    expect(layer().shine, Shine.reverse);
    final before = layer().light;
    tilt.add(AccelerometerEvent(-4, 9, 0, DateTime(2026)));
    await tester.pump();
    await tester.pump();
    expect(layer().light.dx, greaterThan(before.dx));
    await tester.drag(find.byType(ShineCard), const Offset(-40, 0));
    await tester.pump();
    expect(layer().light, isNot(before));
  });

  testWidgets('dans le classeur, seules les cartes possédées brillent, sans bouger', (tester) async {
    await open(tester, sample(), home: const BinderScreen(binderId: 'a'));
    await tester.pumpAndSettle();
    final layers = tester.widgetList<ShineLayer>(find.byType(ShineLayer)).toList();
    expect(layers.map((l) => l.shine), [Shine.reverse]);
    expect(layers.single.strength, .5);
    expect(find.byType(ShineCard), findsNothing);
  });

  testWidgets('la fiche montre le prix payé, la valeur du jour et l’écart', (tester) async {
    await open(
      tester,
      sample(),
      home: const CardScreen(itemId: '1'),
      client: _priced(),
    );
    await tester.pumpAndSettle();
    expect(find.text('Payée'), findsOneWidget);
    expect(find.text('0,45\u00A0€'), findsOneWidget);
    expect(find.text('Vaut aujourd’hui'), findsOneWidget);
    expect(find.text('2\u00A0€'), findsOneWidget);
    expect(find.text('+1,55\u00A0€ depuis l’achat (+344 %)'), findsOneWidget);
  });

  testWidgets('la valeur tient compte de l’état', (tester) async {
    final worn = sample().copyWith(
      items: [
        for (final i in sample().items)
          if (i.id == '1') i.copyWith(condition: 'PL') else i,
      ],
    );
    await open(
      tester,
      worn,
      home: const CardScreen(itemId: '1'),
      client: _priced(),
    );
    await tester.pumpAndSettle();
    expect(find.text('0,90\u00A0€'), findsOneWidget);
    expect(find.textContaining('état PL : 45 %'), findsOneWidget);
  });

  testWidgets('les chiffres montrent celles qui ont le plus monté', (tester) async {
    final app = await open(
      tester,
      sample(),
      home: const StatsScreen(personId: 'moi'),
      client: _priced(),
    );
    // Fichier et réseau factice : en temps réel.
    await tester.runAsync(() => app.read(pricesProvider.notifier).refresh(['fr:xy11-50']));
    await tester.pumpAndSettle();
    expect(find.text('Celles qui ont le plus monté'), findsOneWidget);
    expect(find.text('+1,55\u00A0€ depuis l’achat (+344 %)'), findsWidgets);
  });

  testWidgets('tirer l’étagère vers le bas relève les prix', (tester) async {
    var asked = 0;
    final app = await open(tester, sample(), client: _priced(onCard: () => asked++));
    await tester.fling(find.text('achat'), const Offset(0, 400), 1000);
    // Les prix se lisent et s'enregistrent dans un vrai fichier : on alterne temps réel
    // et images, le temps que la roue de chargement disparaisse.
    for (var i = 0; i < 20 && find.byType(RefreshProgressIndicator).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(app.read(pricesProvider).prices['fr:xy11-50']?.holo, 2);
    expect(find.text('revente'), findsOneWidget);
    expect(find.text('2\u00A0€'), findsOneWidget);
    // L'écart dit sur quelles cartes il porte.
    expect(find.text('+1,55\u00A0€ sur la carte payée'), findsOneWidget);
  });

  testWidgets('un prix illisible n’est pas enregistré en silence', (tester) async {
    final app = await open(tester, sample(), home: const AddScreen(personId: 'moi'));
    await tapOn(tester, find.text('L’écrire à la main'));
    await tapOn(tester, find.text('Ranger dans le classeur'));
    expect(app.read(libraryProvider).items.length, 5);
    await tester.enterText(find.widgetWithText(TextField, 'Nom'), 'Lamincard');
    await tester.enterText(find.widgetWithText(TextField, 'Prix payé'), 'douze');
    await tapOn(tester, find.text('Ranger dans le classeur'));
    expect(app.read(libraryProvider).items.length, 5);
    await tester.enterText(find.widgetWithText(TextField, 'Prix payé'), '12');
    await tapOn(tester, find.text('Ranger dans le classeur'));
    expect(app.read(libraryProvider).items.last.price, 12);
  });

  testWidgets('reçue, puis annulé', (tester) async {
    final app = await open(tester, sample(), home: const WantedScreen(personId: 'moi'));
    await tapOn(tester, find.text('Reçue'));
    expect(app.read(libraryProvider).item('3')!.status, Status.owned);
    await tapOn(tester, find.text('Annuler'));
    expect(app.read(libraryProvider).item('3')!.status, Status.basket);
  });

  test('liste à envoyer', () {
    expect(
      listAsText('Je la cherche', [sample().item('2')!]),
      'Je la cherche\n\n- Lugulabre (XY Offensive Vapeur 50) STS 50',
    );
  });

  testWidgets('l’artiste compte par illustration et ajoute ce qui manque', (tester) async {
    final app = await open(tester, sample(), home: const ArtistScreen(binderId: 'a'));
    expect(find.text('1 illustration sur 3'), findsOneWidget);
    await tapOn(tester, find.text('Ajouter 2 pochettes vides au classeur'));
    final added = app.read(libraryProvider).items.skip(5);
    expect(added.map((i) => (i.name, i.status)), [('Lampéroie', Status.missing), ('Celebi', Status.missing)]);
    expect(find.textContaining('pochettes vides au classeur'), findsNothing);
  });

  testWidgets('on ne retire pas quelqu’un qui a des cartes', (tester) async {
    final app = await open(tester, sample(), home: const OptionsScreen());
    await tapOn(tester, find.text('Mon frère'));
    await tapOn(tester, find.text('Retirer'));
    expect(find.textContaining('Impossible tant'), findsOneWidget);
    expect(app.read(libraryProvider).people.length, 2);
  });

  testWidgets('aucun débordement, même en très gros caractères', (tester) async {
    final faults = <String>[];
    for (final scale in [1.0, 2.0]) {
      for (final size in [const Size(340, 640), const Size(390, 844), const Size(900, 700)]) {
        for (final home in <Widget?>[
          null,
          const BinderScreen(binderId: 'a'),
          const CardScreen(itemId: '1'),
          const AddScreen(personId: 'moi'),
          const WantedScreen(personId: 'moi'),
          const StatsScreen(personId: 'moi'),
          const ArtistScreen(binderId: 'a'),
          const OptionsScreen(),
        ]) {
          await open(tester, sample(), home: home, size: size, textScale: scale, client: _priced());
          await tester.pumpAndSettle();
          final error = tester.takeException();
          if (error != null) faults.add('$home $size $scale : $error');
          await tester.pumpWidget(const SizedBox());
        }
      }
    }
    expect(faults, isEmpty);
  });
}

/// TCGdex qui donne 1 € la carte normale et 2 € la brillante.
MockClient _priced({void Function()? onCard}) => MockClient((request) async {
  if (!request.url.path.contains('/cards/')) return http.Response('', 500);
  onCard?.call();
  return http.Response(
    jsonEncode({
      'pricing': {
        'cardmarket': {'trend': 1, 'trend-holo': 2},
      },
    }),
    200,
  );
});
