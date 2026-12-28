import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:virtualbinder/domain/sheet_import.dart';
import 'package:xml/xml.dart';

/// Lit les onglets d'un fichier .xlsx. Lève [FormatException] si ce n'en est pas un.
List<SheetTab> readXlsx(Uint8List bytes) {
  try {
    final zip = ZipDecoder().decodeBytes(bytes);
    XmlDocument? open(String path) {
      final file = zip.findFile(path);
      return file == null ? null : XmlDocument.parse(utf8.decode(file.readBytes()!));
    }

    final workbook = open('xl/workbook.xml');
    final links = open('xl/_rels/workbook.xml.rels');
    if (workbook == null || links == null) throw const FormatException('Ce fichier n’est pas un tableur Excel.');
    final targets = {
      for (final r in links.findAllElements('Relationship'))
        r.getAttribute('Id'): r.getAttribute('Target')!.replaceFirst(RegExp('^/?(xl/)?'), ''),
    };
    final strings = [
      for (final si in open('xl/sharedStrings.xml')?.findAllElements('si') ?? const <XmlElement>[])
        // Les lectures phonétiques (rPh) du japonais ne font pas partie du texte.
        si.findAllElements('t').where((t) => t.parentElement?.name.local != 'rPh').map((t) => t.innerText).join(),
    ];
    return [
      for (final sheet in workbook.findAllElements('sheet'))
        SheetTab(
          sheet.getAttribute('name') ?? '',
          _rows(open('xl/${targets[_id(sheet)]}'), strings),
          hidden: (sheet.getAttribute('state') ?? 'visible') != 'visible',
        ),
    ];
  } on FormatException {
    rethrow;
  } on Object {
    throw const FormatException('Ce fichier n’est pas un tableur Excel lisible.');
  }
}

String? _id(XmlElement sheet) => sheet.attributes.where((a) => a.name.qualified == 'r:id').firstOrNull?.value;

List<List<String>> _rows(XmlDocument? sheet, List<String> strings) {
  final rows = <List<String>>[];
  for (final row in sheet?.findAllElements('row') ?? const <XmlElement>[]) {
    final cells = <String>[];
    for (final cell in row.findElements('c')) {
      final column = _column(cell.getAttribute('r') ?? '') ?? cells.length;
      while (cells.length <= column) {
        cells.add('');
      }
      final value = cell.getElement('v')?.innerText ?? '';
      cells[column] = switch (cell.getAttribute('t')) {
        's' => value.isEmpty ? '' : strings[int.parse(value)],
        'inlineStr' => cell.findAllElements('t').map((t) => t.innerText).join(),
        'e' => '',
        _ => value,
      };
    }
    rows.add(cells);
  }
  return rows;
}

int? _column(String reference) {
  final letters = RegExp('^[A-Z]+').stringMatch(reference);
  if (letters == null) return null;
  return letters.codeUnits.fold<int>(0, (n, c) => n * 26 + c - 64) - 1;
}
