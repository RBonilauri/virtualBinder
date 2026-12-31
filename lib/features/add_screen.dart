import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/features/item_form.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/pocket.dart';

/// Cherche une carte dans le catalogue, puis ouvre sa fiche à remplir.
class AddScreen extends ConsumerStatefulWidget {
  const new({required this.personId, this.binderId, this.listId, super.key});

  final String personId;
  final String? binderId;

  /// L'onglet d'où l'on ajoute : la carte y entre d'office.
  final String? listId;

  @override
  ConsumerState<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends ConsumerState<AddScreen> {
  final _query = TextEditingController();
  Timer? _wait;
  String _lang = 'fr';
  List<CatalogCard> _found = const [];

  @override
  void dispose() {
    _wait?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _search() {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      setState(() => _found = ref.read(catalogProvider).search(_query.text, inLangs: {_lang}));
    });
  }

  Future<void> _open(Item item) async {
    final saved = await Navigator.of(context)
        .push(MaterialPageRoute<Item>(builder: (_) => ItemForm(item: item, isNew: true)));
    if (saved != null && mounted) Navigator.pop(context);
  }

  Item _blank({String objectType = ''}) => Item(
    id: newId(),
    personId: widget.personId,
    name: _query.text.trim(),
    binderIds: [?widget.binderId],
    listIds: [?widget.listId],
    objectType: objectType,
  );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(catalogStateProvider);
    final text = Theme.of(context).textTheme;
    final searching = _query.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajouter une carte')),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 12),
            sliver: SliverList.list(
              children: [
                TextField(
                  controller: _query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) {
                    setState(() {});
                    _search();
                  },
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Nom, extension, numéro ou artiste',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final MapEntry(key: lang, value: code) in sheetLang.entries)
                      if (state.catalog.langs.containsKey(lang))
                        Choice(
                          label: languages[code]!,
                          selected: _lang == lang,
                          onPaper: true,
                          onTap: () {
                            setState(() => _lang = lang);
                            _search();
                          },
                        ),
                  ],
                ),
                const SizedBox(height: 12),
                if (state.catalog.isEmpty)
                  Text(
                    state.busy ? 'Le catalogue se charge…' : 'Le catalogue n’est pas encore sur ton téléphone. Connecte-toi à internet, puis réessaie dans Options.',
                  )
                else if (searching && _found.isEmpty)
                  const Text('Aucune carte trouvée. Essaie une autre langue, ou écris-la à la main.')
                else if (!searching)
                  Text('Par exemple « lugulabre offensive 50 » ou « komiya barpau ».', style: text.bodySmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(onPressed: () => _open(_blank()), child: const Text('L’écrire à la main')),
                    TextButton(
                      onPressed: () => _open(_blank(objectType: 'objet')),
                      child: const Text('Ajouter un objet'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Sober.gutter, 0, Sober.gutter, 40),
            sliver: SliverList.builder(
              itemCount: _found.length,
              itemBuilder: (_, i) => CatalogRow(
                card: _found[i],
                onTap: () => _open(
                  itemFromCatalog(
                    _found[i],
                    personId: widget.personId,
                    binderId: widget.binderId,
                    listId: widget.listId,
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

class CatalogRow extends ConsumerWidget {
  const new({required this.card, required this.onTap, super.key});

  final CatalogCard card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final artist = ref.watch(catalogProvider).illustratorOf(card.key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Sober.white,
        borderRadius: Sober.radius,
        child: InkWell(
          borderRadius: Sober.radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              spacing: 12,
              children: [
                SizedBox(
                  width: 52,
                  child: AspectRatio(
                    aspectRatio: cardRatio,
                    child: ClipRRect(
                      borderRadius: const BorderRadius.all(Radius.circular(4)),
                      child: CatalogPicture(cardKey: card.key, name: card.name),
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(card.name, style: text.titleMedium),
                      Text('${card.set.fullName} ${card.number}'),
                      if (artist != null) Text(artist, style: text.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
