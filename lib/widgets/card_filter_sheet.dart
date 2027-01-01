import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/card_filter.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/rarity.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';

/// Rareté, illustrateur et valeur d'une carte, pour [CardFilter.matches].
CardFacts factsOf(Item item, Catalog catalog, Map<String, double> values) {
  final card = catalog.card(item.catalogId);
  return (rarity: card?.rarity ?? item.rarity, illustrator: card?.illustrator, value: values[item.id]);
}

/// Les cartes que garde [filter].
List<Item> applyFilter(CardFilter filter, List<Item> items, Catalog catalog, Map<String, double> values) =>
    filter.isEmpty
    ? items
    : [
        for (final i in items)
          if (filter.matches(i, factsOf(i, catalog, values))) i,
      ];

/// L'entonnoir : ouvre le filtre, plein quand un filtre est en place, avec le nombre de choix.
class FilterButton extends ConsumerWidget {
  const new({required this.items, required this.values, required this.filter, required this.onChanged, super.key});

  /// Toutes les cartes de la vue, avant filtre : les choix proposés en viennent.
  final List<Item> items;
  final Map<String, double> values;
  final CardFilter filter;
  final ValueChanged<CardFilter> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: filter.isEmpty ? 'Filtrer' : 'Filtrer (${filter.count} choix)',
    icon: Badge(
      isLabelVisible: !filter.isEmpty,
      label: Text('${filter.count}'),
      child: Icon(filter.isEmpty ? Icons.filter_alt_outlined : Icons.filter_alt),
    ),
    onPressed: () async {
      final chosen = await showModalBottomSheet<CardFilter>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _FilterSheet(items: items, values: values, start: filter),
      );
      if (chosen != null) onChanged(chosen);
    },
  );
}

/// La ligne sous le tri quand un filtre est en place : combien de cartes il garde, et l'effacer.
class FilterSummary extends StatelessWidget {
  const new({required this.shown, required this.total, required this.onClear, super.key});

  final int shown;
  final int total;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          shown == 0 ? 'Aucune carte ne correspond au filtre' : 'Filtre : $shown sur $total',
          style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: Sober.soft),
        ),
      ),
      TextButton(onPressed: onClear, child: const Text('Effacer le filtre')),
    ],
  );
}

class _FilterSheet extends ConsumerStatefulWidget {
  const new({required this.items, required this.values, required this.start});

  final List<Item> items;
  final Map<String, double> values;
  final CardFilter start;

  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late CardFilter _f = widget.start;
  late final _text = TextEditingController(text: widget.start.text);
  late final _min = TextEditingController(text: _amount(widget.start.minValue));
  late final _max = TextEditingController(text: _amount(widget.start.maxValue));

  static String _amount(double? v) => v == null ? '' : v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 2);

  @override
  void dispose() {
    _text.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _set(CardFilter f) => setState(() => _f = f);

  CardFilter _copy({
    Set<int>? rarities,
    Set<String>? sets,
    Set<String>? languages,
    Set<String>? variants,
    Set<String>? conditions,
    Set<Origin>? origins,
    bool? doubles,
  }) => CardFilter(
    text: _text.text,
    rarities: rarities ?? _f.rarities,
    sets: sets ?? _f.sets,
    languages: languages ?? _f.languages,
    variants: variants ?? _f.variants,
    conditions: conditions ?? _f.conditions,
    origins: origins ?? _f.origins,
    minValue: parsePrice(_min.text),
    maxValue: parsePrice(_max.text),
    doubles: doubles ?? _f.doubles,
  );

  static Set<T> _toggle<T>(Set<T> set, T value) => set.contains(value) ? ({...set}..remove(value)) : {...set, value};

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final items = widget.items;
    final current = _copy();
    final kept = applyFilter(current, items, catalog, widget.values).length;
    final text = Theme.of(context).textTheme;

    // Seuls les choix présents dans la vue sont proposés.
    final ranks = {for (final i in items) rarityRank(factsOf(i, catalog, widget.values).rarity)}.toList()..sort();
    final sets = {
      for (final i in items)
        if (i.setName.isNotEmpty) i.setName,
    }.toList()..sort((a, b) => fold(a).compareTo(fold(b)));
    final langs = {
      for (final i in items)
        if (i.language.isNotEmpty) i.language,
    }.toList()..sort();
    final variants = {
      for (final i in items)
        if (i.variant.isNotEmpty) i.variant,
    }.toList()..sort();
    final states = [
      for (final c in conditions)
        if (items.any((i) => i.condition == c)) c,
    ];
    final origins = [
      for (final o in Origin.values)
        if (items.any((i) => i.origin == o)) o,
    ];

    Widget section(String title, List<Widget> chips) => chips.length < 2
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleSmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: chips),
              ],
            ),
          );
    Widget chip(String label, bool on, VoidCallback tap) =>
        FilterChip(label: Text(label), selected: on, onSelected: (_) => tap());

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .85,
      maxChildSize: .95,
      builder: (context, scroll) => Column(
        children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(Sober.gutter, 0, Sober.gutter, 16),
              children: [
                Text('Filtrer', style: text.titleLarge),
                const SizedBox(height: 12),
                TextField(
                  controller: _text,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Nom, extension, numéro ou illustrateur',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                section('Rareté', [
                  for (final r in ranks)
                    chip(
                      rarityLabels[r]!,
                      _f.rarities.contains(r),
                      () => _set(_copy(rarities: _toggle(_f.rarities, r))),
                    ),
                ]),
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Valeur du jour', style: text.titleSmall),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _min,
                              onChanged: (_) => setState(() {}),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'Au moins (€)'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _max,
                              onChanged: (_) => setState(() {}),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'Au plus (€)'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                section('Extension', [
                  for (final s in sets) chip(s, _f.sets.contains(s), () => _set(_copy(sets: _toggle(_f.sets, s)))),
                ]),
                section('Langue', [
                  for (final l in langs)
                    chip(
                      languages[l] ?? l,
                      _f.languages.contains(l),
                      () => _set(_copy(languages: _toggle(_f.languages, l))),
                    ),
                ]),
                section('Version', [
                  for (final v in variants)
                    chip(v, _f.variants.contains(v), () => _set(_copy(variants: _toggle(_f.variants, v)))),
                ]),
                section('État', [
                  for (final c in states)
                    chip(c, _f.conditions.contains(c), () => _set(_copy(conditions: _toggle(_f.conditions, c)))),
                ]),
                section('Provenance', [
                  for (final o in origins)
                    chip(o.label, _f.origins.contains(o), () => _set(_copy(origins: _toggle(_f.origins, o)))),
                ]),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Seulement les doubles'),
                  value: _f.doubles,
                  onChanged: (v) => _set(_copy(doubles: v)),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sober.gutter, 8, Sober.gutter, 12),
              child: Row(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, CardFilter.none),
                    child: const Text('Tout effacer'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, current),
                    child: Text(kept == 1 ? 'Voir 1 carte' : 'Voir $kept cartes'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
