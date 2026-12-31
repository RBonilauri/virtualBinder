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
import 'package:virtualbinder/features/search_screen.dart';
import 'package:virtualbinder/features/stats_screen.dart';
import 'package:virtualbinder/features/wanted_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/update_card.dart';

void push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

class ShelfScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final person = library.person(ref.watch(currentPersonProvider));
    final binders = library.bindersOf(person.id);
    final tab = ref.watch(shelfTabProvider);
    final aside = tab == ShelfTab.aside;
    // Une carte rangée dans aucun classeur est hors collection.
    final items = library.itemsOf(person.id).where((i) => i.binderIds.isEmpty == aside).toList();
    final prices = ref.watch(pricesProvider.select((s) => s.prices));
    final values = {for (final i in items) i.id: ?valueOf(i, prices[i.catalogId])};
    final owned = items.where((i) => i.status == Status.owned).toList();
    final count = owned.where((i) => !i.isObject).length;
    final worth = owned.fold<double>(0, (sum, i) => sum + (values[i.id] ?? 0) * i.quantity);
    final spent = Tally.of(items).spent;
    // L'écart ne compte que les cartes dont on connaît le prix payé et la valeur.
    final known = owned.where((i) => i.price != null && values[i.id] != null);
    final gained = known.fold<double>(0, (sum, i) => sum + (values[i.id]! - i.price!) * i.quantity);
    final text = Theme.of(context).textTheme;
    final empty = library.binders.isEmpty && library.items.isEmpty;
    return Scaffold(
      floatingActionButton: empty
          ? null
          : FloatingActionButton.extended(
              // Depuis « Hors collection », la carte n'entre dans aucun classeur.
              onPressed: () => push(context, AddScreen(personId: person.id)),
              label: const Text('Ajouter une carte'),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: empty
                              ? Text('virtualBinder', style: text.headlineMedium)
                              : Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Wrap(
                                    crossAxisAlignment: WrapCrossAlignment.end,
                                    spacing: 8,
                                    children: [
                                      Text(euros(worth), style: text.headlineLarge),
                                      Padding(
                                        padding: const EdgeInsets.only(bottom: 6),
                                        child: Text('aujourd’hui', style: text.bodyMedium!.copyWith(color: Sober.soft)),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        IconButton(
                          tooltip: 'Chercher dans mes cartes',
                          icon: const Icon(Icons.search),
                          onPressed: () => push(context, const SearchScreen()),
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
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          [
                            '$count ${count == 1 ? 'carte' : 'cartes'}',
                            '${euros(spent)} payés',
                            if (known.isNotEmpty) '${gained < 0 ? '−' : '+'}${euros(gained.abs())}',
                          ].join(' · '),
                          style: text.bodyMedium!.copyWith(color: Sober.soft),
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final p in library.people)
                            Choice(
                              label: p.name,
                              selected: p.id == person.id,
                              onPaper: true,
                              onTap: () => ref.read(currentPersonProvider.notifier).show(p.id),
                            ),
                        ],
                      ),
                    ],
                    if (!empty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _Pill('À chercher', () => push(context, WantedScreen(personId: person.id))),
                          _Pill('Chiffres', () => push(context, StatsScreen(personId: person.id))),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Padding(padding: EdgeInsets.only(right: 12), child: ShelfTabs()),
                    ],
                  ],
                ),
              ),
              if (empty)
                const SliverFillRemaining(hasScrollBody: false, child: _Welcome())
              else if (aside)
                AsideCards(items: items, values: values)
              else
                _Shelves(binders: binders, library: library, personId: person.id),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Un raccourci discret de l'en-tête.
class _Pill extends StatelessWidget {
  const new(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(48, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: const StadiumBorder(),
      side: const BorderSide(color: Sober.line, width: .8),
      textStyle: Theme.of(context).textTheme.bodyMedium,
    ),
    onPressed: onTap,
    child: Text(label),
  );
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
  const new({required this.binders, required this.library, required this.personId});

  final List<Binder> binders;
  final Library library;
  final String personId;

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
      (spine: _NewSpine(onTap: () => editBinder(context, personId: personId)), cards: 0),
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
