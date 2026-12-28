import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/features/card_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/item_row.dart';

/// Une liste à envoyer à un ami ou à garder sous la main en convention.
String listAsText(String title, List<Item> items) => [
  title,
  '',
  for (final i in items)
    [
      '- ${i.name}',
      if (i.setName.isNotEmpty) '(${'${i.setName} ${i.number}'.trim()})',
      if (i.ref.isNotEmpty) i.ref,
      if (i.variant.isNotEmpty) i.variant,
      if (i.language.isNotEmpty) i.language,
    ].join(' '),
].join('\n');

class WantedScreen extends ConsumerStatefulWidget {
  const new({required this.personId, super.key});

  final String personId;

  @override
  ConsumerState<WantedScreen> createState() => _WantedScreenState();
}

class _WantedScreenState extends ConsumerState<WantedScreen> {
  Status _status = Status.basket;
  String? _binderId;

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final all = library.itemsOf(widget.personId);
    final ofStatus = all.where((i) => i.status == _status).toList();
    final binders = library
        .bindersOf(widget.personId)
        .where((b) => ofStatus.any((i) => i.binderIds.contains(b.id)))
        .toList();
    final only = binders.any((b) => b.id == _binderId) ? _binderId : null;
    final shown = only == null ? ofStatus : ofStatus.where((i) => i.binderIds.contains(only)).toList();
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('À chercher'),
        actions: [
          IconButton(
            tooltip: 'Envoyer cette liste',
            icon: const Icon(Icons.share_outlined),
            onPressed: shown.isEmpty
                ? null
                : () => SharePlus.instance.share(
                    ShareParams(
                      text: listAsText(
                        '${_status.label}${only == null ? '' : ', ${library.binder(only)!.name}'} (${shown.length})',
                        shown,
                      ),
                    ),
                  ),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 40),
        itemCount: shown.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in [Status.basket, Status.wanted, Status.missing])
                      Choice(
                        label: '${s.label} (${all.where((i) => i.status == s).length})',
                        selected: s == _status,
                        onPaper: true,
                        onTap: () => setState(() => _status = s),
                      ),
                  ],
                ),
                if (binders.length > 1) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(20) + 30,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: binders.length + 1,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, b) => b == 0
                          ? Choice(label: 'Tous', selected: only == null, onTap: () => setState(() => _binderId = null))
                          : Choice(
                              label: binders[b - 1].name,
                              selected: only == binders[b - 1].id,
                              onTap: () => setState(() => _binderId = binders[b - 1].id),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                if (shown.isEmpty) Text('Rien ici pour l’instant.', style: text.bodyLarge),
              ],
            );
          }
          final item = shown[i - 1];
          return ItemRow(
            item: item,
            detail: [for (final id in item.binderIds) ?library.binder(id)?.name].join(', '),
            onTap: () => push(context, CardScreen(itemId: item.id)),
            trailing: FilledButton(
              onPressed: () {
                final next = _status == Status.basket ? Status.owned : Status.basket;
                final notifier = ref.read(libraryProvider.notifier)..putItem(item.copyWith(status: next));
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(next == Status.owned ? '${item.name} est reçue.' : '${item.name} est au panier.'),
                      action: SnackBarAction(label: 'Annuler', onPressed: () => notifier.putItem(item)),
                    ),
                  );
              },
              child: Text(_status == Status.basket ? 'Reçue' : 'Au panier'),
            ),
          );
        },
      ),
    );
  }
}
