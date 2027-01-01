import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shelf.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/add_screen.dart';
import 'package:virtualbinder/features/aside_view.dart';
import 'package:virtualbinder/features/binder_form.dart';
import 'package:virtualbinder/features/binder_screen.dart';
import 'package:virtualbinder/features/import_screen.dart';
import 'package:virtualbinder/features/options_screen.dart';
import 'package:virtualbinder/features/sealed_view.dart';
import 'package:virtualbinder/features/search_screen.dart';
import 'package:virtualbinder/features/stats_screen.dart';
import 'package:virtualbinder/features/wanted_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/fill_row.dart';
import 'package:virtualbinder/widgets/update_card.dart';

void push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class ShelfScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final chosenPerson = ref.watch(currentPersonProvider);
    // « Tout » : tous les propriétaires ensemble ; les ajouts vont au propriétaire du téléphone.
    final all = chosenPerson == everyone && library.people.length > 1;
    final person = all ? library.people.first : library.person(chosenPerson);
    final owners = all ? {for (final p in library.people) p.id} : {person.id};
    bool mine(Item i) => owners.contains(i.personId);

    final lists = all ? const <CardList>[] : library.listsOf(person.id);
    final chosen = ref.watch(shelfTabProvider);
    // Un onglet supprimé, ou celui d'une autre personne : retour à la collection.
    final tab = chosen == asideTab || chosen == sealedTab || lists.any((l) => l.id == chosen) ? chosen : collectionTab;
    final list = library.list(tab);
    final sealed = tab == sealedTab;
    final flat = tab == asideTab || (list != null && !list.shelf);
    // Les classeurs de l'onglet : ceux de l'onglet-collection choisi, ou pour « Collection »
    // ceux qui ne sont dans aucun onglet-collection existant.
    final shelves = {
      for (final l in library.lists)
        if (l.shelf) l.id,
    };
    final binders = library.binders
        .where((b) => owners.contains(b.personId))
        .where((b) => list != null && list.shelf ? b.listId == tab : !shelves.contains(b.listId))
        .toList();
    final inBinders = {for (final b in binders) b.id};
    final items = switch (tab) {
      sealedTab => library.items.where((i) => mine(i) && i.isSealed).toList(),
      // Vrac : ni dans un classeur, ni dans un onglet à soi, ni scellé.
      asideTab =>
        library.items.where((i) => mine(i) && !i.isSealed && i.binderIds.isEmpty && i.listIds.isEmpty).toList(),
      _ when !flat => library.items.where((i) => mine(i) && i.binderIds.any(inBinders.contains)).toList(),
      _ => library.itemsInList(tab).where(mine).toList(),
    };
    final prices = ref.watch(pricesProvider.select((s) => s.prices));
    final values = {for (final i in items) i.id: ?valueOf(i, prices[i.catalogId])};
    final owned = items.where((i) => i.status == Status.owned).toList();
    // Les doubles comptent : ce sont des cartes en main.
    final count = owned.where((i) => sealed ? i.isSealed : i.isCard).fold<int>(0, (n, i) => n + i.quantity);
    final worth = owned.fold<double>(0, (sum, i) => sum + (values[i.id] ?? 0) * i.quantity);
    final spent = Tally.of(items).spent;
    // L'écart ne compte que les cartes dont on connaît le prix payé et la valeur.
    // L'écart ne compte que les cartes au prix Cardmarket connu : une valeur estimée au prix
    // payé ne dit rien de ce qu'elle a gagné.
    final known = owned.where((i) => i.price != null && marketValueOf(i, prices[i.catalogId]) != null);
    final gained = known.fold<double>(0, (sum, i) => sum + (values[i.id]! - i.price!) * i.quantity);
    final text = Theme.of(context).textTheme;
    final empty = library.binders.isEmpty && library.items.isEmpty;
    return Scaffold(
      floatingActionButton: empty
          ? null
          : FloatingActionButton.extended(
              // Depuis « Vrac », la carte n'entre dans aucun classeur ; depuis un onglet à soi,
              // elle y entre d'office ; depuis « Scellé », c'est un produit.
              onPressed: sealed
                  ? () => editSealed(context, personId: person.id)
                  : () => push(context, AddScreen(personId: person.id, listId: flat ? list?.id : null)),
              label: Text(sealed ? 'Ajouter un produit' : 'Ajouter une carte'),
            ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => ref.read(refresherProvider).now(),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Sober.gutter, 12, Sober.gutter - 12, 0),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            empty
                                ? 'virtualBinder'
                                : [
                                    if (library.people.length > 1) all ? 'Tout' : person.name,
                                    list?.name ??
                                        switch (tab) {
                                          asideTab => 'Vrac',
                                          sealedTab => 'Scellé',
                                          _ => library.people.length > 1 ? 'Collection' : 'Ma collection',
                                        },
                                  ].join(' · '),
                            style: text.headlineSmall,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Chercher dans mes cartes',
                          icon: const Icon(Icons.search),
                          onPressed: () => push(context, const SearchScreen()),
                        ),
                        if (!empty)
                          IconButton(
                            tooltip: 'À chercher',
                            icon: const Icon(Icons.bookmark_border),
                            onPressed: () => push(context, WantedScreen(personId: person.id)),
                          ),
                        IconButton(
                          tooltip: 'Options',
                          icon: const Icon(Icons.settings_outlined),
                          onPressed: () => push(context, const OptionsScreen()),
                        ),
                      ],
                    ),
                    if (!empty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10, right: 12),
                        child: _Summary(
                          count: count,
                          unit: sealed ? 'produit' : 'carte',
                          spent: spent,
                          worth: values.isEmpty ? null : worth,
                          gained: known.isEmpty ? null : gained,
                          paidCards: known.fold<int>(0, (n, i) => n + i.quantity),
                          onTap: all ? null : () => push(context, StatsScreen(personId: person.id)),
                        ),
                      ),
                    if (ref.watch(saveFailedProvider))
                      const Padding(
                        padding: EdgeInsets.only(top: 12, right: 12),
                        child: Notice(
                          'Le dernier changement n’a pas pu être enregistré. Vérifie la place libre sur ton téléphone.',
                        ),
                      ),
                    const Padding(padding: EdgeInsets.only(right: 12), child: UpdateCard()),
                    if (library.people.length > 1) ...[
                      const SizedBox(height: 14),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: FillRow(
                          labels: [for (final p in library.people) p.name, 'Tout'],
                          spacing: 8,
                          padding: 30,
                          style: text.labelLarge,
                          builder: (i) => i < library.people.length
                              ? Choice(
                                  label: library.people[i].name,
                                  selected: !all && library.people[i].id == person.id,
                                  onPaper: true,
                                  onTap: () => ref.read(currentPersonProvider.notifier).show(library.people[i].id),
                                )
                              : Choice(
                                  label: 'Tout',
                                  selected: all,
                                  onPaper: true,
                                  onTap: () => ref.read(currentPersonProvider.notifier).show(everyone),
                                ),
                        ),
                      ),
                    ],
                    if (!empty) ...[
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: ShelfTabs(current: tab, lists: lists, personId: person.id, canAdd: !all),
                      ),
                    ],
                  ],
                ),
              ),
              if (empty)
                const SliverFillRemaining(hasScrollBody: false, child: _Welcome())
              else if (sealed)
                SealedProducts(items: items)
              else if (flat)
                AsideCards(
                  key: ValueKey(tab),
                  items: items,
                  values: values,
                  empty: list == null
                      ? 'Ici vont les cartes en vrac, que tu as sans les collectionner : sorties de booster, '
                            'bonnes affaires… Ajoute-en une, ou retire une carte de ses classeurs depuis sa fiche.'
                      : 'Aucune carte dans « ${list.name} ». Ajoute-en une, ou coche cet onglet sur la fiche d’une carte.',
                )
              else
                _Shelves(binders: binders, library: library, personId: person.id, listId: list?.id),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Les chiffres de l'en-tête, comme dans le tableur de Pickles : le nombre de cartes en
/// grand, puis l'achat et la revente côte à côte. Un appui ouvre les chiffres détaillés.
class _Summary extends StatelessWidget {
  const new({
    required this.count,
    required this.unit,
    required this.spent,
    required this.worth,
    required this.gained,
    required this.paidCards,
    required this.onTap,
  });

  final int count;

  /// « carte » ou « produit » ; le pluriel est ajouté.
  final String unit;
  final double spent;

  /// Valeur de revente du jour ; nulle quand aucune carte n'a de prix connu.
  final double? worth;

  /// Écart sur les cartes dont on connaît le prix payé et la valeur.
  final double? gained;

  /// Nombre de cartes dont l'écart est connu : seules celles au prix payé noté comptent.
  final int paidCards;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final soft = text.bodySmall!.copyWith(color: Sober.soft);
    Widget half(String label, String value, [String? under]) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Column(
          children: [
            Text(label, style: soft),
            Text(value, style: text.titleMedium, textAlign: TextAlign.center),
            if (under != null) Text(under, style: soft),
          ],
        ),
      ),
    );
    return Material(
      color: Sober.white,
      borderRadius: Sober.radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: 6,
                children: [
                  Text('$count', style: text.headlineMedium),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(count == 1 ? unit : '${unit}s', style: text.bodyMedium!.copyWith(color: Sober.soft)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, thickness: .5, color: Sober.hair),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  half('achat', euros(spent)),
                  const VerticalDivider(width: 1, thickness: .5, color: Sober.hair),
                  half(
                    'revente',
                    worth == null ? 'non notée' : euros(worth!),
                    gained == null
                        ? null
                        : '${gained! < 0 ? '−' : '+'}${euros(gained!.abs())} sur '
                              '${paidCards == 1 ? 'la carte payée' : 'les $paidCards cartes payées'}',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Sober.gutter),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('L’étagère est vide', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Importe ton tableur : chaque onglet devient un classeur. Ou commence avec un classeur vide.'),
        const SizedBox(height: 20),
        FilledButton(onPressed: () => push(context, const ImportScreen()), child: const Text('Importer mon tableur')),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () => editBinder(context), child: const Text('Créer un classeur')),
      ],
    ),
  );
}

class _Shelves extends StatelessWidget {
  const new({required this.binders, required this.library, required this.personId, this.listId});

  final List<Binder> binders;
  final Library library;
  final String personId;

  /// L'onglet-collection affiché ; ses nouveaux classeurs y vont.
  final String? listId;

  static const _gap = 6.0;
  static const _side = 18.0;

  @override
  Widget build(BuildContext context) {
    // Un texte agrandi demande des tranches plus larges pour rester lisible.
    final scale = (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.6);
    final spines = <({Widget spine, int cards})>[
      for (final b in binders)
        if (Tally.of(library.itemsIn(b.id).where((i) => !i.isObject)) case final tally)
          (
            spine: BinderSpine(
              name: b.name,
              color: binderColor(b.color),
              tally: tally,
              onTap: () => push(context, BinderScreen(binderId: b.id)),
            ),
            cards: tally.total,
          ),
      (
        spine: _NewSpine(
          onTap: () => editBinder(context, personId: personId, listId: listId),
        ),
        cards: 0,
      ),
    ];
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final rows = packShelves([
          for (final s in spines) spineWidth(s.cards, scale: scale),
        ], constraints.crossAxisExtent - 2 * _side);
        return SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, r) => Container(
            margin: const EdgeInsets.only(top: 24),
            padding: const EdgeInsets.symmetric(horizontal: _side),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Sober.shelf, width: 6)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: _gap,
              children: [
                for (final (k, i) in rows[r].indexes.indexed)
                  SizedBox(
                    width: rows[r].widths[k],
                    // Des hauteurs un peu différentes, comme sur une vraie étagère.
                    height: const [226.0, 212.0, 220.0, 204.0, 216.0][i * 3 % 5],
                    child: spines[i].spine,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class BinderSpine extends StatelessWidget {
  const new({required this.name, required this.color, required this.onTap, this.tally, this.count, super.key});

  final String name;
  final BinderColor color;
  final Tally? tally;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = tally;
    final lines = t == null ? '$count' : '${t.owned}\nsur ${t.total}';
    final band = color.front.withValues(alpha: .4);
    return Semantics(
      button: true,
      label: t == null ? '$name, $count cartes' : '$name, ${t.owned} cartes sur ${t.total}',
      excludeSemantics: true,
      child: Material(
        color: color.back,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              // Le dos arrondi du classeur : un liseré plus sombre sur le bord droit.
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: 5,
                child: ColoredBox(color: Colors.black.withValues(alpha: .14)),
              ),
              Column(
                children: [
                  const SizedBox(height: 12),
                  Container(height: 2, color: band),
                  const SizedBox(height: 3),
                  Container(height: 1, color: band),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: RotatedBox(
                        quarterTurns: 1,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              name,
                              maxLines: 1,
                              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: color.front),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (t != null && t.total > 0)
                    // La part des cartes possédées, en une fine jauge.
                    Container(
                      height: 4,
                      margin: const EdgeInsets.fromLTRB(8, 0, 10, 8),
                      alignment: Alignment.centerLeft,
                      color: color.front.withValues(alpha: .25),
                      child: FractionallySizedBox(
                        widthFactor: (t.owned / t.total).clamp(0, 1),
                        child: ColoredBox(color: color.front),
                      ),
                    ),
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(6, 0, 9, 10),
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    decoration: const BoxDecoration(
                      color: Sober.white,
                      borderRadius: BorderRadius.all(Radius.circular(3)),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        lines,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, height: 1.15, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewSpine extends StatelessWidget {
  const new({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Nouveau classeur',
    excludeSemantics: true,
    child: Material(
      color: Sober.chip,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
      child: InkWell(
        onTap: onTap,
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add, size: 28),
            SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Nouveau', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    ),
  );
}
