import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';

/// Un onglet lu dans un fichier Excel : ses lignes, en texte.
class SheetTab {
  const new(this.name, this.rows, {this.hidden = false});

  final String name;
  final List<List<String>> rows;
  final bool hidden;
}

/// Ce qu'un tableur donnera, avant de toucher à quoi que ce soit.
class ImportPreview {
  const new({required this.binders, required this.items, required this.skipped});

  final List<Binder> binders;
  final List<Item> items;

  /// Onglets sans colonnes reconnues.
  final List<String> skipped;
}

/// Lit le tableur de collection : un onglet par classeur, colonnes DESCRIPTION, LOC, REF…
///
/// LOC dit à qui est la carte : R (moi), L et Y (les deux autres), PANIER, LISTE.
class SheetImport {
  const new({required this.meId, required this.lId, required this.yId});

  final String meId;
  final String lId;
  final String yId;

  ImportPreview read(List<SheetTab> tabs, {DateTime? now}) {
    final binders = <Binder>[];
    final items = <Item>[];
    final skipped = <String>[];
    for (final tab in tabs.where((t) => !t.hidden)) {
      final header = tab.rows.isEmpty ? const <String>[] : tab.rows.first.map((c) => c.trim().toUpperCase()).toList();
      final start = header.indexOf('DESCRIPTION');
      if (start < 0 || !header.contains('LOC')) {
        if (tab.rows.isNotEmpty) skipped.add(tab.name);
        continue;
      }
      final cards = _columns(header, start);
      final owner = _owner(tab.rows, cards['LOC']!);
      final binder = Binder(id: newId(), personId: owner, name: _title(tab.name), color: binders.length);
      binders.add(binder);
      final second = header.indexOf('DESCRIPTION', start + 1);
      final objects = second < 0 ? null : _columns(header, second);
      for (final row in tab.rows.skip(1)) {
        final card = _card(row, cards, binder, now);
        if (card != null) items.add(card);
      }
      if (objects == null || !objects.containsKey('TYPE')) continue;
      for (final row in tab.rows.skip(1)) {
        final object = _object(row, objects, binder, now);
        if (object != null) items.add(object);
      }
    }
    return ImportPreview(binders: binders, items: items, skipped: skipped);
  }

  /// Les colonnes à partir de [start], jusqu'à la première répétée ou vide.
  Map<String, int> _columns(List<String> header, int start) {
    final found = <String, int>{};
    for (var i = start; i < header.length && header[i].isNotEmpty; i++) {
      if (found.containsKey(header[i])) break;
      found[header[i]] = i;
    }
    return found;
  }

  String _owner(List<List<String>> rows, int loc) {
    final marks = {for (final r in rows.skip(1)) _at(r, loc).toUpperCase()};
    if (marks.contains('R')) return meId;
    if (marks.contains('Y')) return yId;
    if (marks.contains('L')) return lId;
    return meId;
  }

  Item? _card(List<String> row, Map<String, int> columns, Binder binder, DateTime? now) {
    String cell(String key) {
      final value = _at(row, columns[key] ?? -1);
      return value == '-' ? '' : value;
    }

    final description = cell('DESCRIPTION').replaceAll('_', ' ').trim();
    if (description.isEmpty) return null;
    final loc = cell('LOC').toUpperCase();
    final title = splitTitle(description);
    var language = cell('LANGUE').toUpperCase();
    var bought = readComment(cell('COMM'));
    // Quelques lignes ont la provenance dans la colonne de la langue.
    if (language.isNotEmpty && !languages.containsKey(language)) {
      final moved = readComment(cell('LANGUE'));
      if (bought.origin == Origin.unknown) {
        bought = (price: bought.price, origin: moved.origin, detail: moved.detail, note: bought.note);
      }
      language = '';
    }
    final condition = cell('ETAT').toUpperCase().replaceAll(' ', '');
    final notes = [
      if (loc == 'BONUS') 'Bonus',
      if (loc.contains('TCG')) 'TCG Pocket',
      if (condition.isNotEmpty && !conditions.contains(condition)) 'État $condition',
      if (bought.note.isNotEmpty) bought.note,
    ];
    return Item(
      id: newId(),
      personId: switch (loc) {
        'R' => meId,
        'L' => lId,
        'Y' => yId,
        _ => binder.personId,
      },
      name: title.name,
      setName: title.setName,
      number: title.number,
      binderIds: [binder.id],
      status: switch (loc) {
        'R' || 'L' || 'Y' => Status.owned,
        'PANIER' => Status.basket,
        'LISTE' => Status.wanted,
        _ => Status.missing,
      },
      ref: cell('REF'),
      language: language,
      variant: _variant(cell('EXTRA')),
      condition: conditions.firstWhere(condition.startsWith, orElse: () => ''),
      rarity: cell('RARETE').toUpperCase(),
      price: bought.price,
      origin: bought.origin,
      originDetail: bought.detail,
      note: notes.join('. '),
      addedAt: now,
    );
  }

  Item? _object(List<String> row, Map<String, int> columns, Binder binder, DateTime? now) {
    String cell(String key) => _at(row, columns[key] ?? -1);
    final name = cell('DESCRIPTION');
    if (name.isEmpty || name == '-') return null;
    final bought = readComment(cell('COMM'));
    final type = cell('TYPE').toLowerCase();
    return Item(
      id: newId(),
      personId: binder.personId,
      name: name,
      binderIds: [binder.id],
      status: cell('LOC').toUpperCase() == 'R' ? Status.owned : Status.missing,
      objectType: type.isEmpty ? 'objet' : type,
      price: bought.price,
      origin: bought.origin,
      originDetail: bought.detail,
      note: [bought.note, cell('COLUMN 6')].where((s) => s.isNotEmpty).join('. '),
      addedAt: now,
    );
  }
}

String _at(List<String> row, int i) => i < 0 || i >= row.length ? '' : row[i].trim();

String _title(String tab) =>
    tab == tab.toUpperCase() && tab.length > 1 ? '${tab[0]}${tab.substring(1).toLowerCase()}' : tab;

String _variant(String extra) {
  final s = extra.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return '';
  return '${s[0].toUpperCase()}${s.substring(1).toLowerCase()}';
}

/// « Lugulabre (XY Offensive Vapeur 50) » donne le nom, l'extension et le numéro.
({String name, String setName, String number}) splitTitle(String description) {
  final match = RegExp(r'^(.*?)\s*\((.*)\)\s*$').firstMatch(description);
  if (match == null) return (name: description, setName: '', number: '');
  final inside = match[2]!.trim().replaceAll(RegExp(r'\s+'), ' ');
  final last = RegExp(r'^(.*?)\s*((?:[A-Za-z]{1,4})?\d+[a-z]?)$').firstMatch(inside);
  // « 151 » seul, ou « 30e anniversaire », ne sont pas des numéros.
  if (last == null || last[1]!.isEmpty) return (name: match[1]!.trim(), setName: inside, number: '');
  return (name: match[1]!.trim(), setName: last[1]!.trim(), number: last[2]!);
}

/// La colonne COMM contient soit un prix, soit une provenance, soit une remarque.
({double? price, Origin origin, String detail, String note}) readComment(String comment) {
  final text = comment.trim();
  if (text.isEmpty || text == '-') return (price: null, origin: Origin.unknown, detail: '', note: '');
  final price = parsePrice(text);
  if (price != null) return (price: price, origin: Origin.unknown, detail: '', note: '');
  final low = fold(text);
  final origin = switch (low) {
    'booster' => Origin.booster,
    'cardmarket' || 'cm' => Origin.cardmarket,
    'lbc' || 'leboncoin' => Origin.leboncoin,
    'ebay' => Origin.ebay,
    'mercari' => Origin.mercari,
    _ when low == 'collec' || low.startsWith('collec ') => Origin.friend,
    _ => Origin.unknown,
  };
  if (origin == Origin.unknown) {
    return (price: null, origin: origin, detail: '', note: text == '?' ? 'Prix à vérifier' : text);
  }
  final friend = origin == Origin.friend ? text.substring('collec'.length).trim() : '';
  final detail = friend.isEmpty ? '' : '${friend[0].toUpperCase()}${friend.substring(1)}';
  return (price: null, origin: origin, detail: detail, note: '');
}
