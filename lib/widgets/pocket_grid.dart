import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/widgets/pocket.dart';

/// Les cartes posées sur le fond, en grille, comme dans un classeur : 2 ou 3 colonnes au
/// choix de Pickles sur un téléphone, autant que la place le permet sur un écran large.
class PocketGrid extends ConsumerWidget {
  const new({required this.items, required this.values, required this.onTap, super.key});

  final List<Item> items;

  /// Valeur du jour de chaque carte, par identifiant.
  final Map<String, double> values;
  final void Function(Item) onTap;

  static const side = 12.0;
  static const gap = 8.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(columnsProvider);
    final shineOn = ref.watch(shineOnProvider);
    final catalog = ref.watch(catalogProvider);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: side),
      sliver: SliverLayoutBuilder(
        builder: (context, constraints) {
          final room = constraints.crossAxisExtent;
          final columns = math.max(chosen, ((room + 2 * side) / (chosen == 2 ? 220 : 150)).floor());
          final width = (room - gap * (columns - 1)) / columns;
          return SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: gap,
              mainAxisSpacing: 14,
              mainAxisExtent: pocketHeight(context, width),
            ),
            itemCount: items.length,
            itemBuilder: (_, i) => Pocket(
              key: ValueKey(items[i].id),
              item: items[i],
              value: values[items[i].id],
              shine: shineOn ? shineOf(items[i], catalog.card(items[i].catalogId)?.rarity) : Shine.none,
              number: numberLabel(items[i], catalog.card(items[i].catalogId)),
              onTap: () => onTap(items[i]),
            ),
          );
        },
      ),
    );
  }
}
