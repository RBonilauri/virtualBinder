// Rend les reflets sur une carte factice, en PNG, pour les regarder (RENDU=1 seulement).
// Vérifie aussi, à chaque passage, que le reflet au repos ne blanchit pas la carte.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/widgets/shine.dart';

/// Une carte factice : cadre jaune, illustration en bandes de couleur, zone de texte claire.
class _FakeCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => Container(
    color: const Color(0xFFF2D35B),
    padding: const EdgeInsets.all(12),
    child: ColoredBox(
      color: const Color(0xFFE6E2D6),
      child: Column(
        children: [
          const SizedBox(height: 26),
          Expanded(
            flex: 46,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in const [Color(0xFF5B7FA6), Color(0xFF8FB46A), Color(0xFFD98C5F), Color(0xFF6A5B8C)])
                  Expanded(child: ColoredBox(color: c)),
              ],
            ),
          ),
          const Expanded(flex: 44, child: SizedBox()),
        ],
      ),
    ),
  );
}

Future<ui.Image> _render(WidgetTester tester, Shine shine, Offset light) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: SizedBox(
            width: 300,
            height: 420,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const _FakeCard(),
                ShineLayer(shine: shine, light: light),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(boundary.toImage))!;
}

Future<double> _brightness(WidgetTester tester, ui.Image image) async {
  final data = (await tester.runAsync(() => image.toByteData()))!;
  final bytes = data.buffer.asUint8List();
  var sum = 0;
  for (var i = 0; i < bytes.length; i += 4) {
    sum += bytes[i] + bytes[i + 1] + bytes[i + 2];
  }
  return sum / (bytes.length / 4 * 3 * 255);
}

void main() {
  testWidgets('au repos, un reflet ne blanchit pas la carte', (tester) async {
    final plain = await _brightness(tester, await _render(tester, Shine.none, const Offset(.5, .5)));
    for (final shine in Shine.values.where((s) => s != Shine.none)) {
      final lit = await _brightness(tester, await _render(tester, shine, const Offset(.35, .25)));
      expect(lit - plain, lessThan(.06), reason: '$shine éclaircit trop la carte');
    }
  });

  testWidgets('rendu des reflets en images', (tester) async {
    final out = Directory('build/reflets')..createSync(recursive: true);
    for (final shine in Shine.values) {
      for (final (name, light) in const [('repos', Offset(.35, .25)), ('incline', Offset(.8, .7))]) {
        final image = await _render(tester, shine, light);
        final png = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
        File('${out.path}/${shine.name}-$name.png').writeAsBytesSync(Uint8List.sublistView(png));
      }
    }
  }, skip: Platform.environment['RENDU'] != '1');
}
