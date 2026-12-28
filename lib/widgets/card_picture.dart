import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/app/state.dart';
import 'package:virtualbinder/domain/library.dart';

/// Remplacé dans les tests, où il n'y a pas de réseau.
final networkPictureProvider = Provider<Widget Function(String url, Widget fallback)>(
  (ref) =>
      (url, fallback) => CachedNetworkImage(
        imageUrl: url,
        fit: BoxFit.cover,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (_, _) => fallback,
        errorWidget: (_, _, _) => fallback,
      ),
);

/// Change quand une photo est remplacée, pour que l'image se recharge.
final photoVersionProvider = NotifierProvider<PhotoVersion, int>(PhotoVersion.new);

class PhotoVersion extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// La photo de Pickles, sinon l'image du catalogue, sinon un paysage.
class CardPicture extends ConsumerWidget {
  const new({required this.item, this.large = false, super.key});

  final Item item;
  final bool large;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(photoVersionProvider);
    final fallback = Landscape(seed: item.name);
    final photo = ref.watch(filesProvider).photo(item.id);
    if (photo.existsSync()) {
      return Image(image: _VersionedFile(photo, version), fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback);
    }
    final url = ref.watch(catalogProvider).imageOf(item.catalogId, large: large);
    return url == null ? fallback : ref.watch(networkPictureProvider)(url, fallback);
  }
}

/// Même fichier, autre version : l'image précédente ne reste pas en mémoire.
class _VersionedFile extends FileImage {
  const new(super.file, this.version);

  final int version;

  @override
  bool operator ==(Object other) => other is _VersionedFile && other.file.path == file.path && other.version == version;

  @override
  int get hashCode => Object.hash(file.path, version);
}

class CatalogPicture extends ConsumerWidget {
  const new({required this.cardKey, required this.name, super.key});

  final String cardKey;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(catalogProvider).imageOf(cardKey);
    final fallback = Landscape(seed: name);
    return url == null ? fallback : ref.watch(networkPictureProvider)(url, fallback);
  }
}

/// Le petit paysage des cartes sans image, toujours le même pour un même nom.
class Landscape extends StatelessWidget {
  const new({required this.seed, super.key});

  final String seed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _LandscapePainter(seed.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0x7FFFFFFF)),
    size: Size.infinite,
  );
}

class _LandscapePainter extends CustomPainter {
  const new(this.seed);

  final int seed;

  static const _skies = [
    [Color(0xFF5E5A7C), Color(0xFFE5D6A0), Color(0xFF54788A), Color(0xFF34505F)],
    [Color(0xFFBFD5DB), Color(0xFFFFFFFF), Color(0xFF7299A6), Color(0xFFD2B78B)],
    [Color(0xFFDDBFB3), Color(0xFFA5483C), Color(0xFF7B6B85), Color(0xFF51465E)],
    [Color(0xFFE3CF97), Color(0xFFB96A50), Color(0xFF6A918B), Color(0xFF3E6163)],
    [Color(0xFFD0AFC0), Color(0xFFF1EBD0), Color(0xFF725A7D), Color(0xFF4A3A56)],
    [Color(0xFFCBD7B8), Color(0xFFD9BE72), Color(0xFF7C9670), Color(0xFF4C6B4A)],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final colors = _skies[seed % _skies.length];
    final w = size.width;
    final h = size.height;
    Path hill(double y, double bump) => Path()
      ..moveTo(0, h * y)
      ..quadraticBezierTo(w * .25, h * (y - bump), w * .52, h * (y - .01))
      ..quadraticBezierTo(w * .8, h * (y + bump * .7), w, h * (y - bump * .5))
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = colors[0])
      ..drawCircle(Offset(w * (seed.isEven ? .7 : .3), h * .3), w * .16, Paint()..color = colors[1])
      ..drawPath(hill(.6, .15), Paint()..color = colors[2])
      ..drawPath(hill(.8, .1), Paint()..color = colors[3]);
  }

  @override
  bool shouldRepaint(_LandscapePainter old) => old.seed != seed;
}

File? existingPhoto(WidgetRef ref, String itemId) {
  final file = ref.read(filesProvider).photo(itemId);
  return file.existsSync() ? file : null;
}
