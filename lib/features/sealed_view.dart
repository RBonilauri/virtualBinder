import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';

/// Le volet « Scellé » : boosters, ETB, tins, coffrets… d'un propriétaire, les plus chers
/// d'abord. Un produit vaut son prix payé tant que Cardmarket n'est pas relié au scellé.
class SealedProducts extends StatelessWidget {
  const new({required this.items, super.key});

  final List<Item> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SliverPadding(
        padding: EdgeInsets.fromLTRB(Sober.gutter, 20, Sober.gutter, 0),
        sliver: SliverToBoxAdapter(
          child: Text('Ici vont tes produits scellés : boosters, ETB, tins, coffrets… Ajoute le premier.'),
        ),
      );
    }
    final sorted = [...items]..sort((a, b) => ((b.price ?? 0) * b.quantity).compareTo((a.price ?? 0) * a.quantity));
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(Sober.gutter, 14, Sober.gutter, 0),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 118,
        ),
        itemCount: sorted.length,
        itemBuilder: (context, i) => _SealedTile(item: sorted[i]),
      ),
    );
  }
}

class _SealedTile extends StatelessWidget {
  const new({required this.item});

  final Item item;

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
                  if (item.price == null) 'prix non noté' else '${euros(item.price!)} pièce',
                ].join(' · '),
                style: soft,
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
  late int _quantity = widget.item?.quantity ?? 1;
  late Origin _origin = widget.item?.origin ?? Origin.unknown;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  void _save() {
    if (_kind.isEmpty) return setState(() => _error = 'Choisis le genre de produit');
    final price = _price.text.trim().isEmpty ? null : parsePrice(_price.text);
    if (_price.text.trim().isNotEmpty && price == null) return setState(() => _error = 'Prix illisible');
    final set = _set.trim();
    final name = _name.text.trim().isEmpty ? [_kind, if (set.isNotEmpty) set].join(' ') : _name.text.trim();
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
          ),
        );
    Navigator.pop(context);
  }

  Future<void> _remove() async {
    await ref.read(libraryProvider.notifier).removeItem(widget.item!.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sets = <String>{for (final s in ref.watch(catalogProvider).langs['fr']?.sets ?? const <CatalogSet>[]) s.name}
        .toList();
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(Sober.gutter, 0, Sober.gutter, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Text(widget.item == null ? 'Nouveau produit scellé' : 'Modifier le produit', style: text.headlineSmall),
          ChoiceGroup<String>(
            title: 'Quel produit ?',
            values: sealedKinds,
            label: (k) => k,
            isSelected: (k) => k == _kind,
            onTap: (k) => setState(() {
              _kind = k;
              _error = null;
            }),
          ),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _set),
            optionsBuilder: (value) {
              final wanted = fold(value.text);
              return wanted.isEmpty ? const [] : sets.where((s) => fold(s).contains(wanted)).take(20);
            },
            onSelected: (v) => _set = v,
            fieldViewBuilder: (_, controller, focus, submit) => TextField(
              controller: controller,
              focusNode: focus,
              onChanged: (v) => _set = v,
              decoration: const InputDecoration(labelText: 'Extension (facultatif)'),
            ),
          ),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nom (facultatif)',
              helperText: 'Sinon : le genre et l’extension',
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
