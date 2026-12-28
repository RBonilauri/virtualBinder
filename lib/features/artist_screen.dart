import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/add_screen.dart';
import 'package:virtualbinder/features/item_form.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';

/// Les cartes d'un illustrateur, comptées par illustration : en avoir une en
/// français compte aussi pour l'anglais, qui partage la même image.
({List<CatalogCard> all, Set<String> owned, List<CatalogCard> lacking}) artistProgress(
  Catalog catalog,
  Library library,
  Binder binder,
  Set<String> langs,
) {
  final all = catalog.byIllustrator(binder.illustrator ?? '', inLangs: langs);
  final mine = library.itemsOf(binder.personId);
  String art(String key) => key.startsWith('fr:') || key.startsWith('en:') ? key.substring(3) : key;
  final owned = {
    for (final i in mine)
      if (i.status == Status.owned && i.catalogId != null) art(i.catalogId!),
  };
  return (
    all: all,
    owned: {
      for (final c in all)
        if (owned.contains(art(c.key))) c.key,
    },
    lacking: [
      for (final c in all)
        if (!owned.contains(art(c.key))) c,
    ],
  );
}

class ArtistScreen extends ConsumerStatefulWidget {
  const new({required this.binderId, super.key});

  final String binderId;

  @override
  ConsumerState<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends ConsumerState<ArtistScreen> {
  bool _onlyLacking = true;
  bool _japanese = false;

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final catalog = ref.watch(catalogProvider);
    final binder = library.binder(widget.binderId);
    if (binder == null) return const Scaffold();
    final langs = _japanese ? {'ja'} : {'fr', 'en'};
    final progress = artistProgress(catalog, library, binder, langs);
    final shown = _onlyLacking ? progress.lacking : progress.all;
    // Déjà dans le classeur, sous n'importe quel statut.
    final listed = {for (final i in library.itemsIn(binder.id)) i.artworkId};
    final toAdd = progress.lacking.where((c) => !listed.contains(c.id)).toList();
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(binder.illustrator ?? binder.name)),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 40),
        itemCount: shown.length + 1,
        itemBuilder: (context, i) {
          if (i > 0) {
            final card = shown[i - 1];
            return CatalogRow(
              card: card,
              onTap: () => push(
                context,
                ItemForm(
                  item: itemFromCatalog(card, personId: binder.personId, binderId: binder.id),
                  isNew: true,
                ),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${count(progress.owned.length, 'illustration')} sur ${progress.all.length}',
                style: text.titleMedium,
              ),
              const SizedBox(height: 4),
              Text('D’après le catalogue TCGdex, qui n’a pas toutes les promos.', style: text.bodySmall),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Choice(
                    label: 'Il m’en manque',
                    selected: _onlyLacking,
                    onPaper: true,
                    onTap: () => setState(() => _onlyLacking = !_onlyLacking),
                  ),
                  Choice(
                    label: 'Français et anglais',
                    selected: !_japanese,
                    onPaper: true,
                    onTap: () => setState(() => _japanese = false),
                  ),
                  Choice(
                    label: 'Japonais',
                    selected: _japanese,
                    onPaper: true,
                    onTap: () => setState(() => _japanese = true),
                  ),
                ],
              ),
              if (toAdd.isNotEmpty) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () {
                    ref.read(libraryProvider.notifier).addItems([
                      for (final c in toAdd)
                        itemFromCatalog(
                          c,
                          personId: binder.personId,
                          binderId: binder.id,
                        ).copyWith(status: Status.missing, condition: ''),
                    ]);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${toAdd.length} pochettes vides ajoutées à ${binder.name}.')),
                    );
                  },
                  child: Text(
                    toAdd.length == 1
                        ? 'Ajouter 1 pochette vide au classeur'
                        : 'Ajouter ${toAdd.length} pochettes vides au classeur',
                  ),
                ),
              ],
              const SizedBox(height: 14),
            ],
          );
        },
      ),
    );
  }
}
