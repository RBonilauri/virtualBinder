import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/card_filter.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/rarity.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_filter_sheet.dart';
import 'package:virtualbinder/widgets/fill_row.dart';
import 'package:virtualbinder/widgets/pocket_grid.dart';

enum _Sort {
  name('Par nom'),
  value('Les plus chères aujourd’hui'),
  paid('Les plus chères à l’achat'),
  gain('Celles qui ont le plus monté'),
  rarity('Les plus rares'),
  dex('Par numéro de Pokédex'),
  released('Par date de sortie'),
  recent('Les dernières ajoutées');

  new(this.label);
  final String label;
}

/// Un onglet à plat : « Vrac » (les cartes rangées ni dans un classeur ni dans un onglet) ou un
/// onglet créé par Pickles. Les cartes, les plus chères d'abord.
class AsideCards extends ConsumerStatefulWidget {
  const new({required this.items, required this.values, required this.empty, super.key});

  final List<Item> items;
  final Map<String, double> values;

  /// Ce qu'on dit quand l'onglet est vide.
  final String empty;

  @override
  ConsumerState<AsideCards> createState() => _AsideCardsState();
}

class _AsideCardsState extends ConsumerState<AsideCards> {
  _Sort _sort = _Sort.value;
  CardFilter _filter = CardFilter.none;

  List<Item> get _sorted {
    final values = widget.values;
    final list = applyFilter(_filter, [...widget.items], ref.read(catalogProvider), values).toList();
    switch (_sort) {
      case _Sort.name:
        list.sort((a, b) => fold(a.name).compareTo(fold(b.name)));
      case _Sort.paid:
        list.sort((a, b) => (b.price ?? -1).compareTo(a.price ?? -1));
      case _Sort.rarity:
        // Les plus rares d'abord ; à rareté égale, par date de sortie.
        final catalog = ref.read(catalogProvider);
        int rank(Item i) => rarityRank(catalog.card(i.catalogId)?.rarity ?? i.rarity);
        list.sort((a, b) {
          final byRank = rank(b).compareTo(rank(a));
          return byRank != 0 ? byRank : catalog.byRelease(a, b);
        });
      case _Sort.dex:
        list.sort(ref.read(catalogProvider).byDex);
      case _Sort.released:
        list.sort(ref.read(catalogProvider).byRelease);
      case _Sort.value:
        list.sort((a, b) => (values[b.id] ?? -1).compareTo(values[a.id] ?? -1));
      case _Sort.gain:
        // Sans prix payé ou sans valeur, pas d'écart : à la fin.
        double gain(Item i) =>
            i.price == null || values[i.id] == null ? double.negativeInfinity : values[i.id]! - i.price!;
        list.sort((a, b) => gain(b).compareTo(gain(a)));
      case _Sort.recent:
        return list.reversed.toList();
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(catalogProvider);
    final shown = _sorted;
    if (widget.items.isEmpty) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 20, Sober.gutter, 0),
        sliver: SliverToBoxAdapter(child: Text(widget.empty)),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        // Les mêmes tris que dans un classeur, et le choix 2 ou 3 colonnes.
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Sober.gutter - 8, 6, Sober.gutter - 8, 6),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Expanded(
                  child: PopupMenuButton<_Sort>(
                    tooltip: 'Trier',
                    initialValue: _sort,
                    onSelected: (v) => setState(() => _sort = v),
                    itemBuilder: (_) => [for (final s in _Sort.values) PopupMenuItem(value: s, child: Text(s.label))],
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: [
                            const Icon(Icons.sort, color: Sober.soft),
                            const SizedBox(width: 8),
                            Flexible(child: Text(_sort.label, style: Theme.of(context).textTheme.bodyLarge)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                FilterButton(
                  items: widget.items,
                  values: widget.values,
                  filter: _filter,
                  onChanged: (f) => setState(() => _filter = f),
                ),
                IconButton(
                  tooltip: ref.watch(columnsProvider) == 3 ? 'Cartes plus grandes' : 'Plus de cartes par ligne',
                  icon: Icon(ref.watch(columnsProvider) == 3 ? Icons.grid_view : Icons.view_module_outlined),
                  onPressed: () => ref.read(columnsProvider.notifier).set(ref.read(columnsProvider) == 3 ? 2 : 3),
                ),
              ],
            ),
          ),
        ),
        if (!_filter.isEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Sober.gutter, 0, Sober.gutter - 8, 6),
            sliver: SliverToBoxAdapter(
              child: FilterSummary(
                shown: shown.length,
                total: widget.items.length,
                onClear: () => setState(() => _filter = CardFilter.none),
              ),
            ),
          ),
        PocketGrid(
          items: shown,
          values: widget.values,
          onTap: (item) => push(context, CardScreen(itemId: item.id)),
        ),
      ],
    );
  }
}

/// Les onglets de l'accueil, juste au-dessus du contenu : Collection, Vrac, Scellé, puis
/// ceux de Pickles. Un appui long sur l'un des siens le renomme ou le supprime ; « + » en
/// crée un. Ils défilent de côté quand ils ne tiennent pas sur la largeur.
class ShelfTabs extends ConsumerWidget {
  const new({required this.current, required this.lists, required this.personId, this.canAdd = true, super.key});

  final String current;
  final List<CardList> lists;
  final String personId;

  /// Faux pour « Tout » : un onglet à soi appartient à un propriétaire.
  final bool canAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = [
      (collectionTab, 'Collection'),
      (asideTab, 'Vrac'),
      (sealedTab, 'Scellé'),
      for (final l in lists) (l.id, l.name),
    ];
    final style = Theme.of(context).textTheme.titleSmall!;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: Sober.chip, borderRadius: Sober.radius),
      child: FillRow(
        labels: [for (final (_, label) in tabs) label],
        padding: 34,
        style: style,
        builder: (i) {
          final (id, label) = tabs[i];
          return Semantics(
            selected: current == id,
            button: true,
            child: Material(
              color: current == id ? Sober.white : Colors.transparent,
              borderRadius: const BorderRadius.all(Radius.circular(8)),
              child: InkWell(
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                onTap: () => ref.read(shelfTabProvider.notifier).show(id),
                onLongPress: lists.any((l) => l.id == id) ? () => _manage(context, ref, id) : null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44, minWidth: 64),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: style.copyWith(color: current == id ? Sober.ink : Sober.soft),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        trailing: canAdd
            ? IconButton(
                tooltip: 'Nouvel onglet',
                icon: const Icon(Icons.add, color: Sober.soft),
                onPressed: () => _create(context, ref),
              )
            : null,
      ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final answer = await showDialog<({String name, bool shelf})>(
      context: context,
      builder: (_) => const _NameDialog(title: 'Nouvel onglet'),
    );
    final name = answer?.name.trim() ?? '';
    if (name.isEmpty) return;
    // Un onglet à soi est une liste de cartes à plat ; les collections partagées sont des
    // propriétaires (Options).
    final list = CardList(id: newId(), personId: personId, name: name);
    ref.read(libraryProvider.notifier).putList(list);
    ref.read(shelfTabProvider.notifier).show(list.id);
  }

  Future<void> _manage(BuildContext context, WidgetRef ref, String id) async {
    final list = ref.read(libraryProvider).list(id);
    if (list == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('Renommer'), onTap: () => Navigator.pop(context, 'renommer')),
            ListTile(title: const Text('Supprimer'), onTap: () => Navigator.pop(context, 'supprimer')),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (choice == 'renommer') {
      final name = await _askName(context, title: 'Renommer', initial: list.name);
      if (name != null) ref.read(libraryProvider.notifier).putList(list.copyWith(name: name));
    } else if (choice == 'supprimer') {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Supprimer « ${list.name} » ?'),
          content: const Text('Les cartes restent dans ta collection et dans leurs classeurs.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Garder')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
          ],
        ),
      );
      if (sure == true) ref.read(libraryProvider.notifier).removeList(id);
    }
  }
}

/// Demande un nom ; null si l'on annule ou s'il est vide.
Future<String?> _askName(BuildContext context, {required String title, String initial = ''}) async {
  final answer = await showDialog<({String name, bool shelf})>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );
  final clean = answer?.name.trim() ?? '';
  return clean.isEmpty ? null : clean;
}

/// La fenêtre garde son champ jusqu'à sa disparition complète, animation comprise.
class _NameDialog extends StatefulWidget {
  const new({required this.title, this.initial = ''});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _field = TextEditingController(text: widget.initial);

  void _done() => Navigator.pop(context, (name: _field.text, shelf: false));

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _field,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Nom', hintText: 'À vendre, Prêtées…'),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      FilledButton(onPressed: _done, child: Text(widget.initial.isEmpty ? 'Créer' : 'Enregistrer')),
    ],
  );
}
