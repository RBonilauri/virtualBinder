import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/xlsx.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/sheet_import.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/update_card.dart';

/// Le fichier choisi, ou null. Remplacé dans les tests.
final pickFileProvider = Provider<Future<Uint8List?> Function(List<String> extensions)>(
  (ref) => (extensions) async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensions);
    return picked.isEmpty ? null : picked.first.readAsBytes();
  },
);

class ImportScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final _l = TextEditingController(text: 'Mon frère');
  final _y = TextEditingController(text: 'Mon ami');
  List<SheetTab>? _tabs;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _l.dispose();
    _y.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(pickFileProvider)(['xlsx']);
      final tabs = bytes == null ? null : await _read(bytes);
      if (tabs != null && _build(tabs).binders.isEmpty) {
        throw const FormatException(
          'Aucun onglet reconnu. Il faut des colonnes DESCRIPTION et LOC sur la première ligne.',
        );
      }
      if (mounted) setState(() => _tabs = tabs ?? _tabs);
    } on FormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Exception {
      if (mounted) setState(() => _error = 'Le fichier n’a pas pu être ouvert.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static Future<List<SheetTab>> _read(Uint8List bytes) => Isolate.run(() => readXlsx(bytes));

  Library _build(List<SheetTab> tabs) => buildImport(
    ref.read(libraryProvider),
    tabs,
    lName: _l.text.trim().isEmpty ? 'L' : _l.text.trim(),
    yName: _y.text.trim().isEmpty ? 'Y' : _y.text.trim(),
  );

  Future<void> _import() async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notifier = ref.read(libraryProvider.notifier);
    final next = _build(_tabs!);
    try {
      await notifier.replace(next);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'L’import n’a pas pu être enregistré. Rien n’a changé.';
      });
      return;
    }
    ref.read(currentPersonProvider.notifier).show(next.people.first.id);
    final linked = notifier.link(ref.read(catalogProvider));
    navigator.popUntil((r) => r.isFirst);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${next.binders.length} classeurs importés. ${linked == 0 ? 'Les images arrivent avec le catalogue.' : '$linked cartes reconnues.'}',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final tabs = _tabs;
    final replacing = ref.watch(libraryProvider).items.isNotEmpty;
    final preview = tabs == null ? null : _build(tabs);
    return Scaffold(
      appBar: AppBar(title: const Text('Importer mon tableur')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 40),
        children: [
          if (preview == null) ...[
            Text(
              'Dans Google Sheets : Fichier, Télécharger, Microsoft Excel (.xlsx). Puis choisis ce fichier ici.',
              style: text.bodyLarge,
            ),
            const SizedBox(height: 10),
            Text(
              'Chaque onglet devient un classeur. R, L et Y disent à qui est la carte, PANIER et LISTE où elle en est.',
              style: text.bodyLarge,
            ),
          ] else ...[
            Text('Voici ce que j’ai lu', style: text.headlineSmall),
            const SizedBox(height: 12),
            for (final p in preview.people) ...[
              _PersonSummary(name: p.name, library: preview, personId: p.id),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
            Text('Comment les appeler ?', style: text.titleMedium),
            const SizedBox(height: 10),
            TextField(
              controller: _l,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'L'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _y,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Y'),
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 16), Notice(_error!)],
          const SizedBox(height: 20),
          if (preview != null && replacing) ...[
            const Notice('L’import remplace ta collection actuelle. Tu pourras revenir en arrière dans Options.'),
            const SizedBox(height: 12),
          ],
          if (_busy)
            const Center(child: CircularProgressIndicator())
          else ...[
            if (preview != null) ...[
              FilledButton(onPressed: _import, child: const Text('Importer')),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: _pick, child: const Text('Choisir un autre fichier')),
            ] else
              FilledButton(onPressed: _pick, child: const Text('Choisir le fichier')),
          ],
        ],
      ),
    );
  }
}

class _PersonSummary extends StatelessWidget {
  const new({required this.name, required this.library, required this.personId});

  final String name;
  final Library library;
  final String personId;

  @override
  Widget build(BuildContext context) {
    final items = library.itemsOf(personId);
    final cards = Tally.of(items.where((i) => !i.isObject));
    final objects = items.where((i) => i.isObject).length;
    final basket = items.where((i) => i.status == Status.basket).length;
    final binders = library.bindersOf(personId).length;
    return Notice(
      [
        name,
        '${count(cards.owned, 'carte')}, ${count(binders, 'classeur')}',
        if (basket > 0) '$basket au panier',
        if (objects > 0) count(objects, 'objet'),
      ].join('\n'),
    );
  }
}
