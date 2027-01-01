import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/data/files.dart';
import 'package:virtualbinder/data/updater.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/import_screen.dart';
import 'package:virtualbinder/features/shelf_screen.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/update_card.dart';

class OptionsScreen extends ConsumerWidget {
  const new({super.key});

  Future<void> _backup(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref.read(filesProvider).backup(ref.read(libraryProvider));
      final now = DateTime.now();
      String two(int n) => n.toString().padLeft(2, '0');
      final name = 'virtualbinder-${now.year}-${two(now.month)}-${two(now.day)}.zip';
      final file = File('${(await getTemporaryDirectory()).path}/$name');
      await file.writeAsBytes(bytes);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: 'application/zip')]));
    } on Exception {
      messenger.showSnackBar(const SnackBar(content: Text('La sauvegarde n’a pas pu être préparée.')));
    }
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String message) => messenger.showSnackBar(SnackBar(content: Text(message)));
    try {
      final bytes = await ref.read(pickFileProvider)(['zip']);
      if (bytes == null) return;
      final backup = AppFiles.readBackup(bytes);
      if (!context.mounted) return;
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restaurer cette sauvegarde ?'),
          content: Text(
            'Elle contient ${backup.library.binders.length} classeurs et ${backup.library.items.length} lignes. '
            'Elle remplace ta collection actuelle ; tu pourras revenir en arrière.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Restaurer')),
          ],
        ),
      );
      if (sure != true) return;
      await ref.read(libraryProvider.notifier).replace(backup.library, photos: backup.photos);
      ref.read(photoVersionProvider.notifier).bump();
      ref.read(currentPersonProvider.notifier).show(backup.library.people.first.id);
      say('Sauvegarde restaurée.');
    } on FormatException catch (e) {
      say(e.message);
    } on Exception {
      say('La sauvegarde n’a pas pu être lue.');
    }
  }

  /// RY, RL… créés comme onglets deviennent des propriétaires, avec leurs cartes.
  Future<void> _toOwners(BuildContext context, WidgetRef ref) async {
    final library = ref.read(libraryProvider);
    final counts = <String, int>{};
    for (final l in library.lists.where((l) => !l.shelf)) {
      final name = l.name.trim();
      counts[name] = (counts[name] ?? 0) + library.itemsInList(l.id).length;
    }
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Transformer tes onglets en propriétaires ?'),
        content: Text(
          '${[for (final MapEntry(:key, :value) in counts.entries) '$key : ${count(value, 'carte')}'].join('\n')}\n\n'
          'Chacun devient un propriétaire, comme toi, avec sa collection, son vrac et son scellé. '
          'Ses cartes passent dans son vrac. Les onglets de même nom sont fusionnés. '
          'Tu pourras revenir en arrière depuis Options.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Transformer')),
        ],
      ),
    );
    if (sure != true) return;
    await ref.read(libraryProvider.notifier).replace(library.listsToOwners());
    ref.read(shelfTabProvider.notifier).show(collectionTab);
    messenger.showSnackBar(const SnackBar(content: Text('C’est fait : choisis le propriétaire en haut de l’accueil.')));
  }

  Future<void> _undo(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(libraryProvider.notifier).undoReplace();
      ref.read(currentPersonProvider.notifier).show(ref.read(libraryProvider).people.first.id);
      messenger.showSnackBar(const SnackBar(content: Text('Ta collection d’avant est revenue.')));
    } on Exception {
      messenger.showSnackBar(const SnackBar(content: Text('Impossible de revenir en arrière.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final catalog = ref.watch(catalogStateProvider);
    final update = ref.watch(updaterProvider);
    final updater = ref.read(updaterProvider.notifier);
    final text = Theme.of(context).textTheme;
    final date = catalog.updated;
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(title, style: text.titleMedium),
          ...children,
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Options')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 8, Sober.gutter, 40),
        children: [
          section('Les collections que tu tiens', [
            for (final p in library.people)
              Material(
                color: Sober.white,
                borderRadius: Sober.radius,
                child: ListTile(
                  title: Text(p.name),
                  subtitle: Text(count(library.bindersOf(p.id).length, 'classeur')),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: () => _editPerson(context, ref, p),
                ),
              ),
            OutlinedButton(onPressed: () => _editPerson(context, ref, null), child: const Text('Ajouter quelqu’un')),
            if (library.lists.any((l) => !l.shelf))
              TextButton(
                onPressed: () => unawaited(_toOwners(context, ref)),
                child: const Text('Transformer mes onglets en propriétaires'),
              ),
          ]),
          section('Affichage', [
            Material(
              color: Sober.white,
              borderRadius: Sober.radius,
              child: SwitchListTile(
                title: const Text('Reflets sur les cartes'),
                subtitle: const Text('Holo, reverse, or… selon la brillance de la carte'),
                value: ref.watch(shineOnProvider),
                onChanged: (on) => ref.read(shineOnProvider.notifier).set(on: on),
              ),
            ),
          ]),
          section('Sauvegarde', [
            const Text(
              'Ta collection n’est que sur ce téléphone. Envoie-toi une sauvegarde de temps en temps, sur Drive ou par mail.',
            ),
            FilledButton(
              onPressed: () => unawaited(_backup(context, ref)),
              child: const Text('Sauvegarder ma collection'),
            ),
            OutlinedButton(
              onPressed: () => unawaited(_restore(context, ref)),
              child: const Text('Restaurer une sauvegarde'),
            ),
            OutlinedButton(
              onPressed: () => push(context, const ImportScreen()),
              child: const Text('Importer mon tableur'),
            ),
            if (ref.read(filesProvider).hasUndo)
              TextButton(
                onPressed: () => unawaited(_undo(context, ref)),
                child: const Text('Annuler le dernier import, la dernière restauration ou transformation'),
              ),
          ]),
          section('Catalogue de cartes', [
            Text(
              catalog.busy
                  ? 'Chargement du catalogue…'
                  : catalog.catalog.isEmpty
                  ? 'Le catalogue n’est pas encore téléchargé.'
                  : '${catalog.catalog.size} cartes en ${catalog.catalog.langs.length} langues'
                        '${date == null ? '' : ', du ${date.toLocal().day}/${date.toLocal().month}/${date.toLocal().year}'}.',
            ),
            if (catalog.failed) const Text('Le téléchargement a échoué. Vérifie ta connexion.'),
            OutlinedButton(
              onPressed: catalog.busy ? null : () => unawaited(ref.read(catalogStateProvider.notifier).refresh()),
              child: const Text('Actualiser le catalogue'),
            ),
          ]),
          section('Mise à jour', [
            Text(updateMessage(update)),
            if (update.step == UpdateStep.downloading)
              LinearProgressIndicator(value: update.progress == 0 ? null : update.progress)
            else if (update.release != null)
              FilledButton(onPressed: updater.install, child: const Text('Installer'))
            else
              OutlinedButton(
                onPressed: updater.busy ? null : updater.check,
                child: const Text('Chercher une mise à jour'),
              ),
          ]),
          Text(
            'Cartes, images et prix : TCGdex. virtualBinder est une app personnelle, sans lien avec Nintendo ni The Pokémon Company.',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

Future<void> _editPerson(BuildContext context, WidgetRef ref, Person? person) => showDialog<void>(
  context: context,
  builder: (_) => _PersonDialog(person: person),
);

class _PersonDialog extends ConsumerStatefulWidget {
  const new({this.person});

  final Person? person;

  @override
  ConsumerState<_PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends ConsumerState<_PersonDialog> {
  late final _name = TextEditingController(text: widget.person?.name);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _error = 'Il faut un nom');
    ref.read(libraryProvider.notifier).putPerson(Person(id: widget.person?.id ?? newId(), name: name));
    Navigator.pop(context);
  }

  void _remove() {
    final current = ref.read(currentPersonProvider);
    final removed = ref.read(libraryProvider.notifier).removePerson(widget.person!.id);
    if (!removed) {
      return setState(() => _error = 'Impossible tant qu’il y a des classeurs ou des cartes à ce nom.');
    }
    if (current == widget.person!.id) {
      ref.read(currentPersonProvider.notifier).show(ref.read(libraryProvider).people.first.id);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.person == null ? 'Ajouter quelqu’un' : 'Modifier'),
    content: TextField(
      controller: _name,
      autofocus: true,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(labelText: 'Nom', errorText: _error, errorMaxLines: 3, fillColor: Sober.paper),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      if (widget.person != null && widget.person!.id != ref.read(libraryProvider).people.first.id)
        TextButton(onPressed: _remove, child: const Text('Retirer')),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      FilledButton(onPressed: _save, child: const Text('Enregistrer')),
    ],
  );
}
