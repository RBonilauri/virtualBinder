import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/choice.dart';

/// Crée un classeur, ou modifie [binder]. Rend le classeur enregistré.
/// Un nouveau classeur va dans l'onglet-collection [listId] (null : « Collection »).
Future<Binder?> editBinder(BuildContext context, {Binder? binder, String? personId, String? listId}) =>
    showModalBottomSheet<Binder>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _BinderForm(binder: binder, personId: personId, listId: listId),
    );

class _BinderForm extends ConsumerStatefulWidget {
  const new({this.binder, this.personId, this.listId});

  final Binder? binder;
  final String? personId;
  final String? listId;

  @override
  ConsumerState<_BinderForm> createState() => _BinderFormState();
}

class _BinderFormState extends ConsumerState<_BinderForm> {
  late final _name = TextEditingController(text: widget.binder?.name);
  late String _artist = widget.binder?.illustrator ?? '';
  late int _color = widget.binder?.color ?? ref.read(libraryProvider).binders.length;
  late String _person = widget.binder?.personId ?? widget.personId ?? ref.read(currentPersonProvider);
  late String? _list = widget.binder == null ? widget.listId : widget.binder!.listId;
  bool _missingName = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _missingName = true);
    final artist = _artist.trim();
    final notifier = ref.read(libraryProvider.notifier);
    final next = (widget.binder ?? Binder(id: newId(), personId: _person, name: name)).copyWith(
      name: name,
      color: _color,
      illustrator: () => artist.isEmpty ? null : artist,
      listId: () => _list,
    );
    notifier.putBinder(next);
    if (next.personId != _person) notifier.giveBinder(next.id, _person);
    Navigator.pop(context, next);
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(libraryProvider).people;
    final artists = ref.watch(catalogProvider).illustrators;
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(Sober.gutter, 0, Sober.gutter, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Text(widget.binder == null ? 'Nouveau classeur' : 'Modifier le classeur', style: text.headlineSmall),
          TextField(
            controller: _name,
            autofocus: widget.binder == null,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Nom', errorText: _missingName ? 'Donne un nom au classeur' : null),
            onChanged: (_) => _missingName ? setState(() => _missingName = false) : null,
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Couleur', style: text.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final (i, c) in binderColors.indexed)
                    Semantics(
                      button: true,
                      selected: i == _color % binderColors.length,
                      label: c.name,
                      child: InkWell(
                        onTap: () => setState(() => _color = i),
                        borderRadius: Sober.radius,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(color: c.back, borderRadius: Sober.radius),
                            child: i == _color % binderColors.length ? Icon(Icons.check, color: c.front) : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (people.length > 1)
            ChoiceGroup<Person>(
              title: 'À qui est-il ?',
              values: people,
              label: (p) => p.name,
              isSelected: (p) => p.id == _person,
              onTap: (p) => setState(() => _person = p.id),
            ),
          if (ref.watch(libraryProvider).listsOf(_person).where((l) => l.shelf).toList() case final tabs
              when tabs.isNotEmpty)
            ChoiceGroup<String?>(
              title: 'Dans quel onglet ?',
              values: [null, for (final t in tabs) t.id],
              label: (id) => id == null ? 'Collection' : tabs.firstWhere((t) => t.id == id).name,
              isSelected: (id) => id == _list,
              onTap: (id) => setState(() => _list = id),
            ),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: _artist),
            optionsBuilder: (value) {
              final wanted = fold(value.text);
              return wanted.isEmpty ? const [] : artists.where((a) => fold(a).contains(wanted)).take(20);
            },
            onSelected: (v) => _artist = v,
            fieldViewBuilder: (_, controller, focus, submit) => TextField(
              controller: controller,
              focusNode: focus,
              onChanged: (v) => _artist = v,
              decoration: const InputDecoration(
                labelText: 'Illustrateur (facultatif)',
                helperText: 'Pour voir toutes ses cartes et celles qui te manquent',
                helperMaxLines: 2,
              ),
            ),
          ),
          FilledButton(onPressed: _save, child: const Text('Enregistrer')),
        ],
      ),
    );
  }
}
