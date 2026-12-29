import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/add_screen.dart';
import 'package:virtualbinder/features/artist_screen.dart';
import 'package:virtualbinder/features/binder_form.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/pocket.dart';

enum _Filter { all, owned, basket, lacking }

enum _Sort { owned, sheet, name, value, paid, gain, released, recent }

class BinderScreen extends ConsumerStatefulWidget {
  const new({required String this.binderId, super.key}) : personId = null;

  /// Les cartes rangées dans aucun classeur.
  const new loose({required String this.personId, super.key}) : binderId = null;

  final String? binderId;
  final String? personId;

  @override
  ConsumerState<BinderScreen> createState() => _BinderScreenState();
}

class _BinderScreenState extends ConsumerState<BinderScreen> {
  _Filter _filter = _Filter.all;
  _Sort _sort = _Sort.released;

  List<Item> _visible(List<Item> items, Map<String, double> values, Catalog catalog) {
    final kept = items
        .where(
          (i) => switch (_filter) {
            _Filter.all => true,
            _Filter.owned => i.status == Status.owned,
            _Filter.basket => i.status == Status.basket,
            _Filter.lacking => i.status == Status.wanted || i.status == Status.missing,
          },
        )
        .toList();
    switch (_sort) {
      case _Sort.owned:
        return [for (final s in Status.values) ...kept.where((i) => i.status == s)];
      case _Sort.sheet:
        break;
      case _Sort.name:
        kept.sort((a, b) => fold(a.name).compareTo(fold(b.name)));
      case _Sort.value:
        kept.sort((a, b) => (values[b.id] ?? -1).compareTo(values[a.id] ?? -1));
      case _Sort.paid:
        kept.sort((a, b) => (b.price ?? -1).compareTo(a.price ?? -1));
      case _Sort.gain:
        // Sans prix payé ou sans valeur, pas d'écart : à la fin.
        double? gain(Item i) => i.price == null || values[i.id] == null ? null : values[i.id]! - i.price!;
        kept.sort((a, b) => (gain(b) ?? double.negativeInfinity).compareTo(gain(a) ?? double.negativeInfinity));
      case _Sort.released:
        // Les plus anciennes d'abord ; sans date (hors catalogue), à la fin.
        final far = DateTime(9999);
        kept.sort((a, b) => (catalog.releasedOf(a.catalogId) ?? far).compareTo(catalog.releasedOf(b.catalogId) ?? far));
      case _Sort.recent:
        return kept.reversed.toList();
    }
    return kept;
  }

  Future<void> _delete(Binder binder) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Supprimer ${binder.name} ?'),
        content: const Text('Les cartes restent dans ta collection, sous « Sans classeur » si elles ne sont que là.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Garder')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Supprimer')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    Navigator.pop(context);
    ref.read(libraryProvider.notifier).removeBinder(binder.id);
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final binder = widget.binderId == null ? null : library.binder(widget.binderId!);
    final items = binder != null
        ? library.itemsIn(binder.id)
        : library.itemsOf(widget.personId ?? '').where((i) => i.binderIds.isEmpty).toList();
    final prices = ref.watch(pricesProvider.select((s) => s.prices));
    final values = {for (final i in items) i.id: ?valueOf(i, prices[i.catalogId])};
    final catalog = ref.watch(catalogProvider);
    final cards = _visible(items.where((i) => !i.isObject).toList(), values, catalog);
    final objects = _visible(items.where((i) => i.isObject).toList(), values, catalog);
    final tally = Tally.of(items.where((i) => !i.isObject));
    final spent = Tally.of(items).spent;
    final worth = items
        .where((i) => i.status == Status.owned)
        .fold<double>(0, (sum, i) => sum + (values[i.id] ?? 0) * i.quantity);
    final text = Theme.of(context).textTheme;
    final color = binder == null ? Sober.soft : binderColor(binder.color).back;
    return Scaffold(
      appBar: AppBar(
        title: Text(binder?.name ?? 'Sans classeur'),
        actions: [
          PopupMenuButton<_Sort>(
            tooltip: 'Trier',
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _Sort.owned, child: Text('Celles que j’ai d’abord')),
              PopupMenuItem(value: _Sort.sheet, child: Text('Dans l’ordre du classeur')),
              PopupMenuItem(value: _Sort.name, child: Text('Par nom')),
              PopupMenuItem(value: _Sort.value, child: Text('Les plus chères aujourd’hui')),
              PopupMenuItem(value: _Sort.paid, child: Text('Les plus chères à l’achat')),
              PopupMenuItem(value: _Sort.gain, child: Text('Celles qui ont le plus monté')),
              PopupMenuItem(value: _Sort.released, child: Text('Par date de sortie')),
              PopupMenuItem(value: _Sort.recent, child: Text('Les dernières ajoutées')),
            ],
          ),
          if (binder != null)
            PopupMenuButton<VoidCallback>(
              tooltip: 'Plus',
              onSelected: (run) => run(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () => editBinder(context, binder: binder),
                  child: const Text('Modifier'),
                ),
                PopupMenuItem(value: () => _delete(binder), child: const Text('Supprimer')),
              ],
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => push(context, AddScreen(personId: binder?.personId ?? widget.personId!, binderId: binder?.id)),
        label: const Text('Ajouter'),
      ),
      body: LayoutBuilder(
        builder: (context, box) {
          final columns = (box.maxWidth / 150).floor().clamp(3, 8);
          final width = (box.maxWidth - 28 - 22 - 12 - 8 * (columns - 1)) / columns;
          final grid = SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 8,
            mainAxisSpacing: 10,
            mainAxisExtent: pocketHeight(context, width),
          );
          SliverGrid pockets(List<Item> list) => SliverGrid.builder(
            gridDelegate: grid,
            itemCount: list.length,
            itemBuilder: (_, i) => Pocket(
              key: ValueKey(list[i].id),
              item: list[i],
              value: values[list[i].id],
              onTap: () => push(context, CardScreen(itemId: list[i].id)),
            ),
          );
          return RefreshIndicator(
            onRefresh: () => ref.read(refresherProvider).now(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 14),
                  sliver: SliverList.list(
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text('${tally.owned} sur ${tally.total}', style: text.titleMedium),
                          Text(
                            [if (worth > 0) 'vaut ${euros(worth)}', 'payé ${euros(spent)}'].join(' · '),
                            style: text.bodyLarge!.copyWith(color: Sober.soft),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: const BorderRadius.all(Radius.circular(3)),
                        child: LinearProgressIndicator(value: tally.ratio, minHeight: 6, color: color),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (value, label) in const [
                            (_Filter.all, 'Tout'),
                            (_Filter.owned, 'J’ai'),
                            (_Filter.basket, 'Panier'),
                            (_Filter.lacking, 'Manquantes'),
                          ])
                            Choice(
                              label: label,
                              selected: _filter == value,
                              onPaper: true,
                              onTap: () => setState(() => _filter = value),
                            ),
                        ],
                      ),
                      if (binder?.illustrator case final artist?) ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () => push(context, ArtistScreen(binderId: binder!.id)),
                          child: Text('Toutes les cartes de $artist'),
                        ),
                      ],
                    ],
                  ),
                ),
                if (cards.isEmpty && objects.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.all(Sober.gutter),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        items.isEmpty
                            ? 'Ce classeur est vide. Ajoute une première carte.'
                            : 'Aucune carte dans cette sélection.',
                        style: text.bodyLarge,
                      ),
                    ),
                  ),
                if (cards.isNotEmpty) _Page(sliver: pockets(cards)),
                if (objects.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(Sober.gutter, 24, Sober.gutter, 10),
                    sliver: SliverToBoxAdapter(child: Text('Objets', style: text.titleMedium)),
                  ),
                  _Page(sliver: pockets(objects)),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 110)),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// La page blanche, avec ses trous d'anneaux sur la gauche.
class _Page extends StatelessWidget {
  const new({required this.sliver});

  final Widget sliver;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    sliver: DecoratedSliver(
      decoration: const _SheetDecoration(),
      sliver: SliverPadding(padding: const EdgeInsets.fromLTRB(22, 12, 12, 12), sliver: sliver),
    ),
  );
}

class _SheetDecoration extends Decoration {
  const new();

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _SheetPainter();
}

class _SheetPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    final sheet = RRect.fromRectAndCorners(
      rect,
      topLeft: const Radius.circular(4),
      bottomLeft: const Radius.circular(4),
      topRight: const Radius.circular(10),
      bottomRight: const Radius.circular(10),
    );
    final line = Paint()
      ..color = Sober.hair
      ..style = PaintingStyle.stroke;
    canvas
      ..drawRRect(sheet, Paint()..color = Sober.white)
      ..drawRRect(sheet, line);
    for (var y = rect.top + 60; y < rect.bottom - 20; y += 124) {
      final center = Offset(rect.left + 11, y);
      canvas
        ..drawCircle(center, 6, Paint()..color = Sober.paper)
        ..drawCircle(center, 6, line);
    }
  }
}
