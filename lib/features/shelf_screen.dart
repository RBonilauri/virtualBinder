import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/add_screen.dart';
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
    final items = library.itemsOf(person.id);
    final loose = items.where((i) => i.binderIds.isEmpty).length;
    final cards = Tally.of(items.where((i) => !i.isObject));
    final all = Tally.of(items);
    final prices = ref.watch(pricesProvider.select((s) => s.prices));
    final worth = items
        .where((i) => i.status == Status.owned)
        .fold<double>(0, (sum, i) => sum + (valueOf(i, prices[i.catalogId]) ?? 0) * i.quantity);
    final text = Theme.of(context).textTheme;
    final empty = library.binders.isEmpty && library.items.isEmpty;
    return Scaffold(
      floatingActionButton: empty
          ? null
          : FloatingActionButton.extended(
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
                padding: const EdgeInsets.fromLTRB(Sober.gutter, 12, 8, 0),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Mes classeurs', style: text.headlineLarge)),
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
                      const SizedBox(height: 18),
                      // Trois chiffres ne tiennent pas toujours côte à côte.
                      Wrap(
                        spacing: 28,
                        runSpacing: 8,
                        children: [
                          _Figure('${cards.owned}', cards.owned == 1 ? 'carte' : 'cartes'),
                          if (worth > 0) _Figure(euros(worth), 'aujourd’hui'),
                          _Figure(euros(all.spent), 'payés'),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => push(context, WantedScreen(personId: person.id)),
                            child: const Text('À chercher'),
                          ),
                          OutlinedButton(
                            onPressed: () => push(context, StatsScreen(personId: person.id)),
                            child: const Text('Chiffres'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (empty)
                const SliverFillRemaining(hasScrollBody: false, child: _Welcome())
              else
                _Shelves(binders: binders, library: library, loose: loose, personId: person.id),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const new(this.value, this.label);

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: Theme.of(context).textTheme.headlineLarge),
      Text(label, style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: Sober.soft)),
    ],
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
  const new({required this.binders, required this.library, required this.loose, required this.personId});

  final List<Binder> binders;
  final Library library;
  final int loose;
  final String personId;

  @override
  Widget build(BuildContext context) {
    final perShelf = MediaQuery.textScalerOf(context).scale(16) > 22 ? 3 : 4;
    final spines = <Widget>[
      for (final b in binders)
        BinderSpine(
          name: b.name,
          color: binderColor(b.color),
          tally: Tally.of(library.itemsIn(b.id).where((i) => !i.isObject)),
          onTap: () => push(context, BinderScreen(binderId: b.id)),
        ),
      if (loose > 0)
        BinderSpine(
          name: 'Sans classeur',
          color: const BinderColor('Gris', Sober.soft),
          count: loose,
          onTap: () => push(context, BinderScreen.loose(personId: personId)),
        ),
      _NewSpine(onTap: () => editBinder(context, personId: personId)),
    ];
    return SliverList.builder(
      itemCount: (spines.length / perShelf).ceil(),
      itemBuilder: (context, row) {
        final from = row * perShelf;
        return Container(
          margin: const EdgeInsets.only(top: 24),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Sober.line, width: 5)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 6,
            children: [
              for (var i = from; i < from + perShelf; i++)
                Expanded(
                  child: i < spines.length
                      // Des classeurs de tailles un peu différentes, comme sur une vraie étagère.
                      ? SizedBox(height: const [226.0, 212.0, 220.0, 204.0, 216.0][i * 3 % 5], child: spines[i])
                      : const SizedBox(),
                ),
            ],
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
    return Semantics(
      button: true,
      label: t == null ? '$name, $count cartes' : '$name, ${t.owned} cartes sur ${t.total}',
      excludeSemantics: true,
      child: Material(
        color: color.back,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        child: InkWell(
          onTap: onTap,
          child: Column(
            children: [
              const SizedBox(height: 15),
              Container(height: 2, color: color.front.withValues(alpha: .45)),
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
                          style: TextStyle(fontSize: 21, fontWeight: FontWeight.w600, color: color.front),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                decoration: const BoxDecoration(color: Sober.white, borderRadius: BorderRadius.all(Radius.circular(2))),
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
