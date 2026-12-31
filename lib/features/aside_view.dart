import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/pocket_grid.dart';

enum _Sort { value, gain, recent }

/// Le volet « Hors collection » : les cartes rangées dans aucun classeur (sorties de
/// booster, bonnes affaires…), à plat, les plus chères d'abord.
class AsideCards extends ConsumerStatefulWidget {
  const new({required this.items, required this.values, super.key});

  final List<Item> items;
  final Map<String, double> values;

  @override
  ConsumerState<AsideCards> createState() => _AsideCardsState();
}

class _AsideCardsState extends ConsumerState<AsideCards> {
  _Sort _sort = _Sort.value;

  List<Item> get _sorted {
    final values = widget.values;
    final list = [...widget.items];
    switch (_sort) {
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
    if (widget.items.isEmpty) {
      return const SliverPadding(
        padding: EdgeInsets.fromLTRB(Sober.gutter, 20, Sober.gutter, 0),
        sliver: SliverToBoxAdapter(
          child: Text(
            'Ici vont les cartes que tu as sans les collectionner : sorties de booster, bonnes affaires… '
            'Ajoute-en une, ou retire une carte de ses classeurs depuis sa fiche.',
          ),
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Sober.gutter, 14, Sober.gutter, 14),
          sliver: SliverToBoxAdapter(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (value, label) in const [
                  (_Sort.value, 'Valeur'),
                  (_Sort.gain, 'Plus monté'),
                  (_Sort.recent, 'Récentes'),
                ])
                  Choice(
                    label: label,
                    selected: _sort == value,
                    onPaper: true,
                    onTap: () => setState(() => _sort = value),
                  ),
              ],
            ),
          ),
        ),
        PocketGrid(
          items: _sorted,
          values: widget.values,
          onTap: (item) => push(context, CardScreen(itemId: item.id)),
        ),
      ],
    );
  }
}

/// Collection ou hors collection : deux boutons côte à côte, juste au-dessus du contenu.
class ShelfTabs extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(shelfTabProvider);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: Sober.chip, borderRadius: Sober.radius),
      child: Row(
        children: [
          for (final (value, label) in const [(ShelfTab.collection, 'Collection'), (ShelfTab.aside, 'Hors collection')])
            Expanded(
              child: Semantics(
                selected: tab == value,
                button: true,
                child: Material(
                  color: tab == value ? Sober.white : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radius.circular(8)),
                  child: InkWell(
                    borderRadius: const BorderRadius.all(Radius.circular(8)),
                    onTap: () => ref.read(shelfTabProvider.notifier).show(value),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Center(
                        child: Text(
                          label,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleSmall!
                              .copyWith(color: tab == value ? Sober.ink : Sober.soft),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
