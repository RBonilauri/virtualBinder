import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:virtualbinder/domain/library.dart';

/// Les fichiers de l'app sur le téléphone. La collection tient dans un seul
/// fichier JSON, remplacé d'un coup pour ne jamais rester à moitié écrit.
class AppFiles {
  new(this.root);

  final Directory root;

  File get _library => File('${root.path}/collection.json');
  File get _previous => File('${root.path}/collection.precedente.json');
  File get _undo => File('${root.path}/collection.avant.json');
  Directory get catalog => Directory('${root.path}/catalogue');
  Directory get photos => Directory('${root.path}/photos');
  File get prices => File('${root.path}/prix.json');
  File get settings => File('${root.path}/reglages.json');

  Future<void> _last = Future.value();

  /// La collection, sinon sa copie précédente si le fichier est abîmé.
  Future<Library> load() async {
    var damaged = false;
    for (final file in [_library, _previous]) {
      if (!file.existsSync()) continue;
      try {
        return Library.fromJson(jsonDecode(await file.readAsString()));
      } on FormatException {
        damaged = true;
      }
    }
    // Ne jamais repartir de zéro par-dessus des données illisibles.
    if (damaged) throw const FormatException('Le fichier de la collection est illisible.');
    return Library.empty();
  }

  /// Les écritures se suivent dans l'ordre des gestes.
  Future<void> save(Library library) => _last = _last.catchError((Object _) {}).then((_) => _write(library));

  Future<void> _write(Library library) async {
    await root.create(recursive: true);
    final next = File('${_library.path}.nouveau');
    await next.writeAsString(jsonEncode(library.toJson()), flush: true);
    if (_library.existsSync()) await _library.copy(_previous.path);
    await next.rename(_library.path);
  }

  /// Avant un import ou une restauration, pour pouvoir revenir en arrière.
  Future<void> keepUndo(Library library) async {
    await root.create(recursive: true);
    await _undo.writeAsString(jsonEncode(library.toJson()), flush: true);
  }

  bool get hasUndo => _undo.existsSync();

  Future<Library> readUndo() async => Library.fromJson(jsonDecode(await _undo.readAsString()));

  Future<void> dropUndo() async {
    if (hasUndo) await _undo.delete();
  }

  File photo(String itemId) => File('${photos.path}/$itemId.jpg');

  Future<void> setPhoto(String itemId, File? source) async {
    final file = photo(itemId);
    if (source == null) {
      if (file.existsSync()) await file.delete();
      return;
    }
    await photos.create(recursive: true);
    await source.copy(file.path);
  }

  /// Une sauvegarde = un .zip avec la collection et les photos.
  Future<Uint8List> backup(Library library) async {
    final zip = Archive();
    final json = utf8.encode(jsonEncode(library.toJson()));
    zip.addFile(ArchiveFile('collection.json', json.length, json));
    for (final item in library.items) {
      final file = photo(item.id);
      if (!file.existsSync()) continue;
      final bytes = await file.readAsBytes();
      zip.addFile(ArchiveFile('photos/${item.id}.jpg', bytes.length, bytes));
    }
    return Uint8List.fromList(ZipEncoder().encode(zip));
  }

  /// Lit une sauvegarde sans rien changer. Lève [FormatException] si elle est mauvaise.
  static ({Library library, Map<String, Uint8List> photos}) readBackup(Uint8List bytes) {
    try {
      final zip = ZipDecoder().decodeBytes(bytes);
      final json = zip.findFile('collection.json');
      if (json == null) throw const FormatException('Ce fichier n’est pas une sauvegarde de virtualBinder.');
      final library = Library.fromJson(jsonDecode(utf8.decode(json.readBytes()!)));
      return (
        library: library,
        // On ne prend que les photos des cartes connues, jamais un chemin venu du fichier.
        photos: {
          for (final item in library.items)
            if (zip.findFile('photos/${item.id}.jpg') case final file?) item.id: file.readBytes()!,
        },
      );
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('Ce fichier n’est pas une sauvegarde de virtualBinder.');
    }
  }

  Future<void> writePhotos(Map<String, Uint8List> all) async {
    await photos.create(recursive: true);
    for (final MapEntry(:key, :value) in all.entries) {
      await photo(key).writeAsBytes(value);
    }
  }
}
