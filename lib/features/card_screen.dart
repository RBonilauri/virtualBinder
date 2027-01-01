import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/binder_screen.dart';
import 'package:virtualbinder/features/item_form.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/pocket.dart';
import 'package:virtualbinder/widgets/shine.dart';

class CardScreen extends ConsumerStatefulWidget {
  const new({required this.itemId, super.key});

  final String itemId;

  @override
  ConsumerState<CardScreen> createState() => _CardScreenState();
}

class _CardScreenState extends ConsumerState<CardScreen> {
  @override
  void initState() {
    super.initState();
    final key = ref.read(libraryProvider).item(widget.itemId)?.catalogId;
    // Hors de la construction de l'écran : le prix arrive quand il arrive.
    if (key != null) {
      unawaited(Future.microtask(() => mounted ? ref.read(pricesProvider.notifier).refresh([key]) : null));
    }
  }

  void _edit(Item item) => push(context, ItemForm(item: item));

  Future<void> _delete(Item item) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer ${item.name} ?'),
        content: const Text('Elle disparaît de tous tes classeurs, avec sa photo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Garder')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    Navigator.pop(context);
    await ref.read(libraryProvider.notifier).removeItem(item.id);
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final item = library.item(widget.itemId);
    if (item == null) return const Scaffold();
    final notifier = ref.read(libraryProvider.notifier);
    final text = Theme.of(context).textTheme;
    final artist = ref.watch(catalogProvider).illustratorOf(item.catalogId);
    final card = ref.watch(catalogProvider).card(item.catalogId);
    final market = ref.watch(pricesProvider.select((s) => s.prices[item.catalogId]));
    final marketPrice = market?.of(item);
    final value = valueOf(item, market);
    final estimated = isEstimate(item, market);
    final share = conditionShare[item.condition] ?? 1;
    final binders = [for (final id in item.binderIds) ?library.binder(id)];
    final back = binders.isEmpty ? binderColors[6] : binderColor(binders.first.color);
    final link = RegExp(r'https?://\S+').stringMatch(item.note);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: back.back,
        foregroundColor: back.front,
        actions: [
          IconButton(tooltip: 'Modifier', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(item)),
          IconButton(tooltip: 'Supprimer', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(item)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(left: 0, right: 0, top: 0, height: 150, child: ColoredBox(color: back.back)),
              Container(
                width: 214,
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Sober.white,
                  borderRadius: Sober.radius,
                  border: Border.all(color: Sober.hair),
                ),
                child: AspectRatio(
                  aspectRatio: cardRatio,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(8)),
                    child: Semantics(
                      label: 'Image de ${item.name}',
                      image: true,
                      child: ShineCard(
                        shine: ref.watch(shineOnProvider)
                            ? shineOf(item, ref.watch(catalogProvider).card(item.catalogId)?.rarity)
                            : Shine.none,
                        child: CardPicture(item: item, large: true),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Sober.gutter, 20, Sober.gutter, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(item.name, style: text.headlineLarge),
                const SizedBox(height: 6),
                Text(
                  [card?.set.name ?? item.setName, numberLabel(item, card)].where((t) => t.isNotEmpty).join(' · '),
                  style: text.bodyLarge!.copyWith(color: Sober.soft),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in Status.values)
                      Choice(
                        label: s.label,
                        selected: s == item.status,
                        onTap: () => notifier.putItem(item.copyWith(status: s)),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      Expanded(
                        child: _Fact(
                          title: 'Payée',
                          value: item.price == null ? null : euros(item.price!),
                          empty: 'Noter le prix',
                          onTap: () => _edit(item),
                        ),
                      ),
                      Expanded(
                        child: _Fact(
                          title: 'Vaut aujourd’hui',
                          value: value == null ? null : euros(value),
                          empty: item.catalogId == null
                              ? 'Pas de prix'
                              : market == null
                              ? 'Prix à relever'
                              : 'Pas de prix',
                          onTap: () => _edit(item),
                        ),
                      ),
                    ],
                  ),
                ),
                if (value != null && item.price != null && !estimated) ...[
                  const SizedBox(height: 8),
                  Text(gap(value - item.price!, item.price!), style: text.titleMedium),
                ],
                if (estimated) ...[
                  const SizedBox(height: 6),
                  Text('Sans prix Cardmarket : valeur estimée au prix payé', style: text.bodySmall),
                ] else if (item.catalogId != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    marketPrice != null
                        ? 'Tendance Cardmarket ${euros(marketPrice)}'
                              '${share < 1 ? ', état ${item.condition} : ${(share * 100).round()} %' : ''}'
                        : market == null
                        ? 'Prix Cardmarket pas encore relevé'
                        : market.known
                        ? 'Pas de prix Cardmarket pour cette version'
                        : 'Cardmarket : prix inconnu pour cette carte',
                    style: text.bodySmall,
                  ),
                ],
                const SizedBox(height: 10),
                _Fact(
                  title: 'D’où vient-elle ?',
                  value: item.origin == Origin.unknown ? null : item.originLabel,
                  empty: 'Noter la provenance',
                  onTap: () => _edit(item),
                ),
                const SizedBox(height: 22),
                Text('Informations', style: text.titleMedium),
                const SizedBox(height: 8),
                _Details(
                  rows: [
                    if (item.isObject) ('Objet', item.objectType),
                    ('Extension', card?.set.name ?? item.setName),
                    if (card != null && card.set.serie.isNotEmpty && card.set.serie != card.set.name)
                      ('Série', card.set.serie),
                    if (card?.set.released case final date?) ('Sortie', longDate(date)),
                    ('Numéro', numberLabel(item, card)),
                    ('Rareté', card?.rarity ?? item.rarity),
                    ('Illustrateur', artist ?? ''),
                    ('Langue', languages[item.language] ?? item.language),
                    if (!item.isObject) ('Version', item.variant.isEmpty ? 'Normale' : item.variant),
                    ('État', item.condition),
                    ('Exemplaires', '${item.quantity}'),
                    ('Classeurs', binders.map((b) => b.name).join(', ')),
                    ('Onglets', [for (final id in item.listIds) ?library.list(id)?.name].join(', ')),
                    if (item.addedAt case final date?) ('Ajoutée le', longDate(date)),
                  ],
                ),
                if (item.note.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('Remarque', style: text.titleMedium),
                  const SizedBox(height: 6),
                  Text(item.note, style: text.bodyLarge),
                  if (link != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
                        child: const Text('Ouvrir le lien'),
                      ),
                    ),
                ],
                const SizedBox(height: 20),
                Text(switch (binders.length) {
                  0 => 'Rangée dans aucun classeur',
                  1 => 'Rangée dans',
                  _ => 'Rangée dans ${binders.length} classeurs',
                }, style: text.titleMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final b in binders)
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: binderColor(b.color).back,
                          foregroundColor: binderColor(b.color).front,
                        ),
                        onPressed: () => push(context, BinderScreen(binderId: b.id)),
                        child: Text(b.name),
                      ),
                    if (binders.isEmpty)
                      OutlinedButton(onPressed: () => _edit(item), child: const Text('Choisir un classeur')),
                  ],
                ),
                for (final other in library.lackingVersions(item)) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                    decoration: BoxDecoration(
                      borderRadius: Sober.radius,
                      border: Border.all(color: Sober.line, width: 1.5),
                    ),
                    child: Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: Text(
                            'La version ${other.variant.isEmpty ? 'normale' : other.variant.toLowerCase()} te manque encore',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        FilledButton(
                          onPressed: () => notifier.putItem(other.copyWith(status: Status.basket)),
                          child: const Text('Au panier'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Les informations de la carte, une par ligne ; les lignes vides ne s'affichent pas.
class _Details extends StatelessWidget {
  const new({required this.rows});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final shown = [
      for (final r in rows)
        if (r.$2.trim().isNotEmpty) r,
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: const BoxDecoration(color: Sober.white, borderRadius: Sober.radius),
      child: Column(
        children: [
          for (final (i, (label, value)) in shown.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                border: i == 0 ? null : const Border(top: BorderSide(color: Sober.hair, width: .5)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  Text(label, style: text.bodyMedium!.copyWith(color: Sober.soft)),
                  Expanded(
                    child: Text(value, textAlign: TextAlign.end, style: text.bodyMedium),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const new({required this.title, required this.value, required this.empty, required this.onTap});

  final String title;
  final String? value;
  final String empty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      color: Sober.white,
      borderRadius: Sober.radius,
      child: InkWell(
        borderRadius: Sober.radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              if (value != null)
                Text(value!, style: text.headlineSmall)
              else
                Text(empty, style: text.titleMedium!.copyWith(decoration: TextDecoration.underline, fontSize: 16)),
            ],
          ),
        ),
      ),
    );
  }
}
