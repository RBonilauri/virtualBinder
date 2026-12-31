import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/catalog.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/features/binder_form.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/choice.dart';
import 'package:virtualbinder/widgets/pocket.dart';

/// Une carte du catalogue, prête à ranger.
Item itemFromCatalog(CatalogCard card, {required String personId, String? binderId, String? listId}) => Item(
  id: newId(),
  personId: personId,
  name: card.name,
  binderIds: [?binderId],
  listIds: [?listId],
  setName: card.set.fullName,
  number: card.number,
  catalogId: card.key,
  language: sheetLang[card.lang] ?? '',
  condition: 'NM',
);

class ItemForm extends ConsumerStatefulWidget {
  const new({required this.item, this.isNew = false, super.key});

  final Item item;
  final bool isNew;

  @override
  ConsumerState<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends ConsumerState<ItemForm> {
  late Item _item = widget.item;
  late final _name = TextEditingController(text: _item.name);
  late final _set = TextEditingController(text: _item.setName);
  late final _number = TextEditingController(text: _item.number);
  late final _variant = TextEditingController(text: _item.variant);
  late final _price = TextEditingController(
    text: _item.price == null ? '' : euros(_item.price!).replaceAll(RegExp('[€\u00A0\u202F ]'), ''),
  );
  late final _friend = TextEditingController(text: _item.originDetail);
  late final _note = TextEditingController(text: _item.note);
  late final _type = TextEditingController(text: _item.objectType);
  final _nameKey = GlobalKey();
  final _priceKey = GlobalKey();
  File? _photo;
  bool _photoRemoved = false;
  String? _nameError;
  String? _priceError;

  @override
  void dispose() {
    for (final c in [_name, _set, _number, _variant, _price, _friend, _note, _type]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(source: source, maxWidth: 1000, maxHeight: 1400, imageQuality: 82);
      if (picked == null || !mounted) return;
      setState(() {
        _photo = File(picked.path);
        _photoRemoved = false;
      });
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La photo n’a pas pu être prise. Vérifie l’autorisation dans Android.')),
      );
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = parsePrice(_price.text);
    setState(() {
      _nameError = name.isEmpty ? 'Il faut un nom' : null;
      _priceError = _price.text.trim().isNotEmpty && price == null ? 'Écris un prix, par exemple 12,50' : null;
    });
    if (_nameError != null || _priceError != null) {
      // L'erreur peut être plus haut que l'écran : on y remonte.
      final field = (_nameError != null ? _nameKey : _priceKey).currentContext;
      if (field != null) await Scrollable.ensureVisible(field, alignment: .3);
      return;
    }
    var next = _item.copyWith(
      name: name,
      setName: _set.text.trim(),
      number: _number.text.trim(),
      variant: _variant.text.trim(),
      price: () => price,
      originDetail: _item.origin == Origin.friend || _item.origin == Origin.other ? _friend.text.trim() : '',
      note: _note.text.trim(),
      objectType: _item.isObject ? (_type.text.trim().isEmpty ? 'objet' : _type.text.trim()) : '',
    );
    final library = ref.read(libraryProvider.notifier);
    final current = ref.read(libraryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final files = ref.read(filesProvider);
    final photos = ref.read(photoVersionProvider.notifier);
    final slot = widget.isNew ? current.slotFor(next) : null;
    if (slot != null) {
      // Elle était déjà attendue : on remplit sa pochette au lieu d'en ajouter une.
      final filled = Item.fromJson(next.toJson()..['id'] = slot.id);
      next = filled.copyWith(
        binderIds: {...slot.binderIds, ...next.binderIds}.toList(),
        ref: slot.ref,
        rarity: slot.rarity,
        note: next.note.isEmpty ? slot.note : next.note,
      );
    } else if (widget.isNew) {
      next = Item.fromJson(next.toJson()..['addedAt'] = DateTime.now().toIso8601String());
    }
    // Plus de lien avec le catalogue si la carte a changé d'identité.
    if (!widget.isNew &&
        next.catalogId != null &&
        (next.number != widget.item.number || next.setName != widget.item.setName)) {
      next = next.copyWith(catalogId: () => null);
      final found = ref.read(catalogProvider).match(next);
      next = next.copyWith(catalogId: () => found?.key);
    }
    library.putItem(next);
    if (_photo != null || _photoRemoved) {
      await files.setPhoto(next.id, _photo);
      photos.bump();
    }
    navigator.pop(next);
    messenger.showSnackBar(
      SnackBar(
        content: Text(slot != null ? '$name était attendue : sa pochette est remplie.' : '$name est enregistrée.'),
      ),
    );
  }

  Future<void> _newBinder() async {
    final binder = await editBinder(context, personId: _item.personId);
    if (binder == null || !mounted) return;
    setState(() => _item = _item.copyWith(binderIds: [..._item.binderIds, binder.id]));
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final binders = library.bindersOf(_item.personId);
    final friends = {...library.friends.take(8), if (_friend.text.isNotEmpty) _friend.text};
    final fromCatalog = _item.catalogId != null;
    final saved = existingPhoto(ref, _item.id);
    final hasPhoto = _photo != null || (saved != null && !_photoRemoved);
    final text = Theme.of(context).textTheme;
    void change(Item next) => setState(() => _item = next);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          !widget.isNew
              ? 'Modifier'
              : _item.isObject
              ? 'Ajouter un objet'
              : 'Ajouter une carte',
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(Sober.gutter, 8, Sober.gutter, 16),
        child: FilledButton(onPressed: _save, child: Text(widget.isNew ? 'Ranger dans le classeur' : 'Enregistrer')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Sober.gutter, 4, Sober.gutter, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(color: Sober.white, borderRadius: Sober.radius),
              child: Row(
                spacing: 14,
                children: [
                  SizedBox(
                    width: 76,
                    child: AspectRatio(
                      aspectRatio: cardRatio,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.all(Radius.circular(5)),
                        child: _photo != null
                            ? Image.file(_photo!, fit: BoxFit.cover)
                            : _photoRemoved
                            ? Landscape(seed: _item.name)
                            : CardPicture(item: _item),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_item.name.isNotEmpty) Text(_item.name, style: text.headlineSmall),
                        if (_item.setName.isNotEmpty) Text('${_item.setName} ${_item.number}'.trim()),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          children: [
                            TextButton(onPressed: () => _pickPhoto(ImageSource.camera), child: const Text('Photo')),
                            TextButton(onPressed: () => _pickPhoto(ImageSource.gallery), child: const Text('Galerie')),
                            if (hasPhoto)
                              TextButton(
                                onPressed: () => setState(() {
                                  _photo = null;
                                  _photoRemoved = true;
                                }),
                                child: const Text('Retirer'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!fromCatalog || !widget.isNew) ...[
              const SizedBox(height: 18),
              TextField(
                key: _nameKey,
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: 'Nom', errorText: _nameError),
              ),
              const SizedBox(height: 10),
              if (_item.isObject)
                TextField(
                  controller: _type,
                  decoration: const InputDecoration(
                    labelText: 'Quel genre d’objet ?',
                    hintText: 'Carte postale, peluche, sleeves…',
                  ),
                )
              else
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _set,
                        decoration: const InputDecoration(labelText: 'Extension'),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _number,
                        decoration: const InputDecoration(labelText: 'Numéro'),
                      ),
                    ),
                  ],
                ),
            ],
            const SizedBox(height: 20),
            ChoiceGroup<Status>(
              title: 'Où en est-elle ?',
              values: Status.values,
              label: (s) => s.label,
              isSelected: (s) => s == _item.status,
              onTap: (s) => change(_item.copyWith(status: s)),
            ),
            const SizedBox(height: 20),
            ChoiceGroup<Origin>(
              title: 'D’où vient-elle ?',
              values: Origin.values.where((o) => o != Origin.unknown),
              label: (o) => o.label,
              isSelected: (o) => o == _item.origin,
              // Toucher à nouveau efface le choix.
              onTap: (o) => change(_item.copyWith(origin: o == _item.origin ? Origin.unknown : o)),
            ),
            if (_item.origin == Origin.friend) ...[
              const SizedBox(height: 20),
              ChoiceGroup<String>(
                title: 'De la collec de qui ?',
                values: friends,
                label: (f) => f,
                isSelected: (f) => f == _friend.text,
                onTap: (f) => setState(() => _friend.text = f),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _friend,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Son prénom'),
              ),
            ],
            if (_item.origin == Origin.other) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _friend,
                decoration: const InputDecoration(labelText: 'Où ?', hintText: 'Convention, boutique…'),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Expanded(
                  child: TextField(
                    key: _priceKey,
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Prix payé',
                      hintText: 'Facultatif',
                      suffixText: '€',
                      errorText: _priceError,
                      errorMaxLines: 2,
                    ),
                  ),
                ),
                _Quantity(
                  value: _item.quantity,
                  onChanged: (q) => change(_item.copyWith(quantity: q)),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text('Dans quel classeur ?', style: text.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in binders)
                  Choice(
                    label: b.name,
                    selected: _item.binderIds.contains(b.id),
                    onTap: () => change(
                      _item.copyWith(
                        binderIds: _item.binderIds.contains(b.id)
                            ? _item.binderIds.where((id) => id != b.id).toList()
                            : [..._item.binderIds, b.id],
                      ),
                    ),
                  ),
                TextButton(onPressed: _newBinder, child: const Text('Nouveau classeur')),
              ],
            ),
            if (ref.watch(libraryProvider).listsOf(_item.personId) case final lists when lists.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Dans quels onglets ?', style: text.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in lists)
                    Choice(
                      label: l.name,
                      selected: _item.listIds.contains(l.id),
                      onTap: () => change(
                        _item.copyWith(
                          listIds: _item.listIds.contains(l.id)
                              ? _item.listIds.where((id) => id != l.id).toList()
                              : [..._item.listIds, l.id],
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (!_item.isObject) ...[
              const SizedBox(height: 20),
              ChoiceGroup<String>(
                title: 'État',
                values: conditions,
                label: (c) => c,
                isSelected: (c) => c == _item.condition,
                onTap: (c) => change(_item.copyWith(condition: c == _item.condition ? '' : c)),
              ),
              const SizedBox(height: 20),
              ChoiceGroup<String>(
                title: 'Langue',
                values: languages.keys,
                label: (l) => languages[l]!,
                isSelected: (l) => l == _item.language,
                onTap: (l) => change(_item.copyWith(language: l == _item.language ? '' : l)),
              ),
              const SizedBox(height: 20),
              ChoiceGroup<String>(
                title: 'Version',
                values: const ['', 'Reverse', 'Holo', '1e edition', 'Holo stamp'],
                label: (v) => v.isEmpty ? 'Normale' : v,
                isSelected: (v) => v == _variant.text,
                onTap: (v) => setState(() => _variant.text = v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _variant,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(labelText: 'Autre version', hintText: 'Cosmos, Master ball…'),
              ),
            ],
            const SizedBox(height: 20),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Remarque', alignLabelWithHint: true),
            ),
          ],
        ),
      ),
    );
  }
}

class _Quantity extends StatelessWidget {
  const new({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 56,
    decoration: const BoxDecoration(color: Sober.white, borderRadius: Sober.radius),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Un exemplaire de moins',
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove),
        ),
        Semantics(
          label: '$value exemplaires',
          excludeSemantics: true,
          child: Text('$value', style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          tooltip: 'Un exemplaire de plus',
          onPressed: value < 999 ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add),
        ),
      ],
    ),
  );
}
