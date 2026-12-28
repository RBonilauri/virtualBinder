import 'dart:async';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/item_row.dart';

const _rarities = {
  'C': 'Commune',
  'U': 'Peu commune',
  'R': 'Rare',
  'HR': 'Holo rare',
  'IR': 'Illustration rare',
  'SIR': 'Illustration spéciale rare',
  'UR': 'Ultra rare',
  'P': 'Promo',
  'TR': 'Turbo',
  'RAD': 'Radieuse',
  'MR': 'Magnifique',
};

class StatsScreen extends ConsumerWidget {
  const new({required this.personId, super.key});

  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final catalog = ref.watch(catalogProvider);
    final prices = ref.watch(pricesProvider);
    final mine = library.itemsOf(personId).where((i) => i.status == Status.owned).toList();
    final cards = mine.where((i) => !i.isObject).toList();
    final priced = mine.where((i) => i.price != null).toList();
    final spent = Tally.of(mine).spent;
    var value = 0.0;
    var valued = 0;
    for (final i in cards) {
      final p = prices.prices[i.catalogId]?.of(i);
      if (p == null) continue;
      value += p * i.quantity;
      valued++;
    }
    final keys = {for (final i in cards) ?i.catalogId};
    final running = prices.done < prices.total;
    final text = Theme.of(context).textTheme;
    final dearest = priced.sorted((a, b) => b.price!.compareTo(a.price!)).take(5).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          personId == library.people.first.id ? 'Mes chiffres' : 'Chiffres, ${library.person(personId).name}',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 40),
        children: [
          Text(euros(spent), style: text.headlineLarge),
          Text('payés, d’après les ${priced.length} prix notés sur ${mine.length}', style: text.bodyLarge),
          const SizedBox(height: 20),
          Text(valued == 0 ? 'Valeur à estimer' : 'Environ ${euros(value)}', style: text.headlineSmall),
          const SizedBox(height: 4),
          Text(
            valued == 0
                ? 'L’app peut relever la tendance Cardmarket de tes cartes reconnues.'
                : 'Tendance Cardmarket de $valued cartes sur ${cards.length}, en bon état. Les autres n’ont pas de prix fiable.',
          ),
          const SizedBox(height: 10),
          if (running)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                LinearProgressIndicator(value: prices.done / prices.total),
                Text('${prices.done} cartes sur ${prices.total}'),
              ],
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: keys.isEmpty ? null : () => unawaited(ref.read(pricesProvider.notifier).refresh(keys)),
                child: Text(valued == 0 ? 'Relever les prix' : 'Actualiser les prix'),
              ),
            ),
          if (!running && prices.failed > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('${prices.failed} prix n’ont pas pu être relevés. Réessaie avec une bonne connexion.'),
            ),
          if (dearest.isNotEmpty) ...[
            const SizedBox(height: 28),
            Text('Tes achats les plus chers', style: text.titleMedium),
            const SizedBox(height: 10),
            for (final i in dearest)
              ItemRow(
                item: i,
                onTap: () => push(context, CardScreen(itemId: i.id)),
              ),
          ],
          _Bars('Par classeur', {
            for (final b in library.bindersOf(personId))
              b.name: library.itemsIn(b.id).where((i) => i.status == Status.owned && i.personId == personId).length,
          }),
          _Bars('D’où elles viennent', _count(mine, (i) => i.originLabel)),
          _Bars('Par rareté', _count(cards, (i) => _rarities[i.rarity] ?? (i.rarity.isEmpty ? 'Non notée' : i.rarity))),
          _Bars('Par état', _count(cards, (i) => i.condition.isEmpty ? 'Non noté' : i.condition)),
          _Bars('Par langue', _count(cards, (i) => languages[i.language] ?? 'Non notée')),
          if (!catalog.isEmpty)
            _Bars(
              'Par illustrateur',
              _count(
                cards.where((i) => catalog.illustratorOf(i.catalogId) != null),
                (i) => catalog.illustratorOf(i.catalogId)!,
              ),
            ),
        ],
      ),
    );
  }

  Map<String, int> _count(Iterable<Item> items, String Function(Item) of) {
    final n = <String, int>{};
    for (final i in items) {
      n.update(of(i), (v) => v + 1, ifAbsent: () => 1);
    }
    return n;
  }
}

class _Bars extends StatelessWidget {
  const new(this.title, this.counts);

  final String title;
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final rows = counts.entries.where((e) => e.value > 0).sortedBy<num>((e) => -e.value).take(12).toList();
    if (rows.isEmpty) return const SizedBox();
    final most = rows.first.value;
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          for (final row in rows)
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(row.key)),
                      Text('${row.value}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  ),
                  FractionallySizedBox(
                    widthFactor: (row.value / most).clamp(.01, 1),
                    child: Container(
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFF45627F),
                        borderRadius: BorderRadius.all(Radius.circular(3)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
