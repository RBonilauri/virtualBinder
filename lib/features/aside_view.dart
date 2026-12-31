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

/// Un onglet à plat : « Hors collection » (les cartes rangées dans aucun classeur) ou un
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
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 20, Sober.gutter, 0),
        sliver: SliverToBoxAdapter(child: Text(widget.empty)),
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

/// Les onglets de l'accueil, juste au-dessus du contenu : Collection, Hors collection, puis
/// ceux de Pickles. Un appui long sur l'un des siens le renomme ou le supprime ; « + » en
/// crée un. Ils défilent de côté quand ils ne tiennent pas sur la largeur.
class ShelfTabs extends ConsumerWidget {
  const new({required this.current, required this.lists, required this.personId, super.key});

  final String current;
  final List<CardList> lists;
  final String personId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = [(collectionTab, 'Collection'), (asideTab, 'Hors collection'), for (final l in lists) (l.id, l.name)];
    final style = Theme.of(context).textTheme.titleSmall!;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(color: Sober.chip, borderRadius: Sober.radius),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (id, label) in tabs)
              Semantics(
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
                          child: Text(label, style: style.copyWith(color: current == id ? Sober.ink : Sober.soft)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            IconButton(
              tooltip: 'Nouvel onglet',
              icon: const Icon(Icons.add, color: Sober.soft),
              onPressed: () => _create(context, ref),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final name = await _askName(context, title: 'Nouvel onglet');
    if (name == null) return;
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
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(title: title, initial: initial),
  );
  final clean = name?.trim() ?? '';
  return clean.isEmpty ? null : clean;
}

/// La fenêtre garde son champ jusqu'à sa disparition complète, animation comprise.
class _NameDialog extends StatefulWidget {
  const new({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _field = TextEditingController(text: widget.initial);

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
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      FilledButton(
        onPressed: () => Navigator.pop(context, _field.text),
        child: Text(widget.initial.isEmpty ? 'Créer' : 'Enregistrer'),
      ),
    ],
  );
}
