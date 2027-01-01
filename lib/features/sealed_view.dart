import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/prices.dart';
import 'package:virtualbinder/data/sealed_store.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';

/// Le volet « Scellé » : boosters, ETB, tins, coffrets… d'un propriétaire, les plus chers
/// d'abord. Un produit vaut son prix payé tant que Cardmarket n'est pas relié au scellé.
class SealedProducts extends ConsumerWidget {
  const new({required this.items, super.key});

  final List<Item> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prices = ref.watch(pricesProvider.select((s) => s.prices));
    if (items.isEmpty) {
      return const SliverPadding(
        padding: EdgeInsets.fromLTRB(Sober.gutter, 20, Sober.gutter, 0),
        sliver: SliverToBoxAdapter(
          child: Text('Ici vont tes produits scellés : boosters, ETB, tins, coffrets… Ajoute le premier.'),
        ),
      );
    }
    double total(Item i) => (valueOf(i, prices[i.catalogId]) ?? 0) * i.quantity;
    final sorted = [...items]..sort((a, b) => total(b).compareTo(total(a)));
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(Sober.gutter, 14, Sober.gutter, 0),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 136,
        ),
        itemCount: sorted.length,
        itemBuilder: (context, i) =>
            _SealedTile(item: sorted[i], market: marketValueOf(sorted[i], prices[sorted[i].catalogId])),
      ),
    );
  }
}

class _SealedTile extends StatelessWidget {
  const new({required this.item, required this.market});

  final Item item;

  /// Prix Cardmarket d'un exemplaire ; null si le produit n'est pas relié ou sans prix.
  final double? market;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final soft = text.bodySmall!.copyWith(color: Sober.soft);
    return Material(
      color: Sober.white,
      borderRadius: Sober.radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => editSealed(context, item: item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [item.sealed, if (item.setName.isNotEmpty) item.setName].join(' · '),
                style: soft,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(item.name, style: text.titleSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              const Spacer(),
              Text(
                [
                  if (item.quantity > 1) '× ${item.quantity}',
                  if (item.price != null) 'payé ${euros(item.price!)}',
                  if (market != null) 'vaut ${euros(market!)}' else 'sans prix Cardmarket',
                ].join(' · '),
                style: soft,
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ajoute un produit scellé à [personId], ou modifie [item].
Future<void> editSealed(BuildContext context, {Item? item, String? personId}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _SealedForm(item: item, personId: personId),
);

class _SealedForm extends ConsumerStatefulWidget {
  const new({this.item, this.personId});

  final Item? item;
  final String? personId;

  @override
  ConsumerState<_SealedForm> createState() => _SealedFormState();
}

class _SealedFormState extends ConsumerState<_SealedForm> {
  late String _kind = widget.item?.sealed ?? '';
  late String _set = widget.item?.setName ?? '';
  late final _name = TextEditingController(text: widget.item?.name);
  late final _price = TextEditingController(
    text: widget.item?.price == null ? '' : euros(widget.item!.price!).replaceAll('\u00A0€', ''),
  );
  late final _search = TextEditingController();
  late int _quantity = widget.item?.quantity ?? 1;
  late Origin _origin = widget.item?.origin ?? Origin.unknown;

  /// La fiche Cardmarket choisie, pour le prix de revente.
  late int? _product = int.tryParse(widget.item?.catalogId?.replaceFirst('cm:', '') ?? '');
  String? _error;

  /// Les produits Cardmarket du genre et de l'extension choisis.
  List<SealedProduct> get _candidates {
    final set = setIdByName(ref.read(catalogProvider))[fold(_set.trim())];
    final inSet = set == null ? null : ref.read(sealedCatalogProvider)[set];
    return inSet == null || _kind.isEmpty ? const [] : productsFor(inSet, _kind);
  }

  /// Après un changement de genre ou d'extension : le produit évident, s'il y en a un.
  void _guess() {
    final candidates = _candidates;
    if (_product == null || !candidates.any((p) => p.id == _product)) _product = obvious(candidates)?.id;
  }

  /// Un produit choisi dans la recherche : genre, extension et fiche suivent.
  void _pick(SealedHit hit) => setState(() {
    _kind = kindOf(hit.product);
    if (hit.setId.isNotEmpty) _set = _frenchSetName(hit.setId) ?? _set;
    _product = hit.product.id;
    _error = null;
    _search.clear();
    FocusScope.of(context).unfocus();
  });

  String? _frenchSetName(String setId) {
    final sets = ref.read(catalogProvider).langs['fr']?.sets ?? const <CatalogSet>[];
    return sets.where((s) => s.id == setId).firstOrNull?.name;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _search.dispose();
    super.dispose();
  }

  void _save() {
    if (_kind.isEmpty) return setState(() => _error = 'Choisis le genre de produit');
    final price = _price.text.trim().isEmpty ? null : parsePrice(_price.text);
    if (_price.text.trim().isNotEmpty && price == null) return setState(() => _error = 'Prix illisible');
    final set = _set.trim();
    final chosen = _product == null ? null : sealedById(ref.read(sealedCatalogProvider), _product!);
    final name = _name.text.trim().isNotEmpty
        ? _name.text.trim()
        : chosen?.product.name ?? [_kind, if (set.isNotEmpty) set].join(' ');
    final base =
        widget.item ??
        Item(
          id: newId(),
          personId: widget.personId ?? ref.read(libraryProvider).people.first.id,
          name: name,
          addedAt: DateTime.now(),
        );
    ref
        .read(libraryProvider.notifier)
        .putItem(
          base.copyWith(
            name: name,
            sealed: _kind,
            setName: set,
            quantity: _quantity,
            price: () => price,
            origin: _origin,
            status: Status.owned,
            catalogId: () => _product == null ? null : 'cm:$_product',
          ),
        );
    if (_product != null) unawaited(ref.read(pricesProvider.notifier).refresh({'cm:$_product'}));
    Navigator.pop(context);
  }

  Future<void> _remove() async {
    await ref.read(libraryProvider.notifier).removeItem(widget.item!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    // Relu quand les produits Cardmarket arrivent.
    ref.watch(sealedCatalogProvider);
    final text = Theme.of(context).textTheme;
    final sets = <String>{for (final s in ref.watch(catalogProvider).langs['fr']?.sets ?? const <CatalogSet>[]) s.name}
        .toList();
    final catalog = ref.watch(sealedCatalogProvider);
    final setNames = ref.watch(setNamesProvider);
    final prices = ref.watch(pricesProvider.select((s) => s.prices));
    final hits = searchSealed(
      catalog,
      _search.text,
      words: ref.watch(frenchWordsProvider),
      setNames: setNames,
      limit: 8,
    );
    final candidates = _candidates;
    final chosen = _product == null ? null : sealedById(catalog, _product!);
    final shown = [
      if (chosen != null && !candidates.any((p) => p.id == chosen.product.id)) chosen.product,
      ...candidates.take(12),
    ];
    final soft = text.bodySmall!.copyWith(color: Sober.soft);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(Sober.gutter, 0, Sober.gutter, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Text(widget.item == null ? 'Nouveau produit scellé' : 'Modifier le produit', style: text.headlineSmall),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Chercher sur Cardmarket',
              hintText: 'first partner, dracaufeu, règne delta…',
              prefixIcon: const Icon(Icons.search),
              helperText: catalog.isEmpty
                  ? 'Produits Cardmarket pas encore chargés : tire l’accueil vers le bas'
                  : null,
            ),
          ),
          if (_search.text.trim().isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hits.isEmpty) Text('Aucun produit Cardmarket ne correspond', style: soft),
                for (final hit in hits)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(hit.product.name),
                    subtitle: Text(
                      [
                        kindOf(hit.product),
                        ?_frenchSetName(hit.setId),
                        if (prices['cm:${hit.product.id}']?.normal case final price?) euros(price),
                      ].join(' · '),
                    ),
                    onTap: () => _pick(hit),
                  ),
              ],
            ),
          ChoiceGroup<String>(
            title: 'Quel produit ?',
            values: sealedKinds,
            label: (k) => k,
            isSelected: (k) => k == _kind,
            onTap: (k) => setState(() {
              _kind = k;
              _error = null;
              _guess();
            }),
          ),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _set),
            optionsBuilder: (value) {
              final wanted = fold(value.text);
              return wanted.isEmpty ? const [] : sets.where((s) => fold(s).contains(wanted)).take(20);
            },
            onSelected: (v) => setState(() {
              _set = v;
              _guess();
            }),
            fieldViewBuilder: (_, controller, focus, submit) => TextField(
              controller: controller,
              focusNode: focus,
              onChanged: (v) => setState(() {
                _set = v;
                _guess();
              }),
              decoration: const InputDecoration(labelText: 'Extension (facultatif)'),
            ),
          ),
          if (shown.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Produit sur Cardmarket', style: text.titleMedium),
                Text('Pour estimer la revente', style: soft),
                for (final p in [...shown, null])
                  Semantics(
                    selected: _product == p?.id,
                    inMutuallyExclusiveGroup: true,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(_product == p?.id ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                      title: Text(p?.name ?? 'Aucun, pas de prix Cardmarket'),
                      onTap: () => setState(() => _product = p?.id),
                    ),
                  ),
              ],
            ),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nom (facultatif)',
              helperText: 'Sinon : le nom Cardmarket, ou le genre et l’extension',
            ),
          ),
          Row(
            children: [
              Expanded(child: Text('Quantité', style: text.titleMedium)),
              IconButton(
                tooltip: 'Un de moins',
                icon: const Icon(Icons.remove),
                onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null,
              ),
              Text('$_quantity', style: text.titleMedium),
              IconButton(
                tooltip: 'Un de plus',
                icon: const Icon(Icons.add),
                onPressed: () => setState(() => _quantity++),
              ),
            ],
          ),
          TextField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Prix payé par produit, en euros (facultatif)'),
          ),
          ChoiceGroup<Origin>(
            title: 'D’où vient-il ?',
            values: Origin.values.where((o) => o != Origin.unknown && o != Origin.booster),
            label: (o) => o.label,
            isSelected: (o) => o == _origin,
            onTap: (o) => setState(() => _origin = o == _origin ? Origin.unknown : o),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          FilledButton(onPressed: _save, child: const Text('Enregistrer')),
          if (widget.item != null) TextButton(onPressed: _remove, child: const Text('Supprimer ce produit')),
        ],
      ),
    );
  }
}
