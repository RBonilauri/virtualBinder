import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/item_row.dart';

/// Cherche partout : nom, extension, référence, artiste, provenance, classeur…
List<Item> searchLibrary(Library library, Catalog catalog, String query) {
  final words = fold(query).split(' ').where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];
  final found = library.items.where((i) {
    final other = catalog.card(i.catalogId);
    final all = fold(
      [
        i.name,
        i.setName,
        i.number,
        i.ref,
        i.variant,
        i.objectType,
        i.originLabel,
        i.note,
        languages[i.language] ?? '',
        catalog.illustratorOf(i.catalogId) ?? '',
        if (other != null) ...[other.name, catalog.twin(other)?.name ?? ''],
        for (final id in i.binderIds) library.binder(id)?.name ?? '',
      ].join(' '),
    );
    return words.every(all.contains);
  }).toList();
  return found..sort((a, b) => a.status.index.compareTo(b.status.index));
}

class SearchScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final found = searchLibrary(library, ref.watch(catalogProvider), _query);
    return Scaffold(
      appBar: AppBar(title: const Text('Chercher')),
      body: ListView.builder(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 40),
        itemCount: found.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Nom, extension, artiste, ami…',
                  ),
                ),
                const SizedBox(height: 12),
                if (_query.trim().isNotEmpty)
                  Text(switch (found.length) {
                    0 => 'Aucune de tes cartes ne correspond.',
                    1 => '1 carte',
                    final n => '$n cartes',
                  }),
                const SizedBox(height: 10),
              ],
            );
          }
          final item = found[i - 1];
          return ItemRow(
            item: item,
            detail: [
              library.person(item.personId).name,
              item.status.label,
              for (final id in item.binderIds) ?library.binder(id)?.name,
            ].join(', '),
            onTap: () => push(context, CardScreen(itemId: item.id)),
          );
        },
      ),
    );
  }
}
