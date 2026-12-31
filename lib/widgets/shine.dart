import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:virtualbinder/domain/shine.dart';

/// Où se trouve l'illustration sur une carte, en moyenne (fraction de la largeur et de la hauteur).
const _art = Rect.fromLTWH(.08, .11, .84, .42);

/// Le reflet d'une carte, à poser par-dessus son image. [light] va de (0, 0) en haut à gauche
/// à (1, 1) en bas à droite ; [strength] de 0 (rien) à 1 (plein effet).
class ShineLayer extends StatelessWidget {
  const new({required this.shine, this.light = const Offset(.35, .25), this.strength = 1, super.key});

  final Shine shine;
  final Offset light;
  final double strength;

  @override
  Widget build(BuildContext context) => shine == Shine.none
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: CustomPaint(painter: _ShinePainter(shine, light, strength), size: Size.infinite),
        );
}

/// L'inclinaison du téléphone. Remplacée dans les tests, où il n'y a pas de capteur.
final tiltProvider = Provider<Stream<AccelerometerEvent> Function()>(
  (ref) =>
      () => accelerometerEventStream(samplingPeriod: SensorInterval.uiInterval),
);

/// Une carte dont le reflet suit l'inclinaison du téléphone et le doigt.
/// Avec les animations réduites, le reflet reste fixe.
class ShineCard extends ConsumerStatefulWidget {
  const new({required this.shine, required this.child, super.key});

  final Shine shine;
  final Widget child;

  @override
  ConsumerState<ShineCard> createState() => _ShineCardState();
}

class _ShineCardState extends ConsumerState<ShineCard> {
  Offset _light = const Offset(.35, .25);
  StreamSubscription<AccelerometerEvent>? _tilt;
  bool _finger = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (still || widget.shine == Shine.none) {
      unawaited(_tilt?.cancel());
      _tilt = null;
    } else {
      _tilt ??= ref
          .read(tiltProvider)()
          .listen(
            _onTilt,
            // Pas de capteur (tests, certains appareils) : le doigt suffit.
            onError: (Object _) {},
            cancelOnError: true,
          );
    }
  }

  void _onTilt(AccelerometerEvent e) {
    // Tant que le doigt est sur la carte, c'est lui qui guide le reflet.
    if (!mounted || _finger) return;
    setState(() => _light = Offset.lerp(_light, lightFromTilt(e.x, e.y), .25)!);
  }

  void _onFinger(Offset local, Size size) {
    _finger = true;
    setState(() => _light = Offset((local.dx / size.width).clamp(0, 1), (local.dy / size.height).clamp(0, 1)));
  }

  @override
  void dispose() {
    unawaited(_tilt?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.shine == Shine.none) return widget.child;
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onPanDown: (d) => _onFinger(d.localPosition, box.biggest),
        onPanUpdate: (d) => _onFinger(d.localPosition, box.biggest),
        onPanEnd: (_) => _finger = false,
        onPanCancel: () => _finger = false,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            ShineLayer(shine: widget.shine, light: _light),
          ],
        ),
      ),
    );
  }
}

/// Où tombe la lumière selon l'inclinaison (gravité en m/s² sur x et y) : téléphone tenu
/// droit devant soi, le reflet est au centre ; penché à gauche, il part à droite.
Offset lightFromTilt(double x, double y) => Offset((.5 - x / 8).clamp(0.0, 1.0), (.5 + (y - 5) / 8).clamp(0.0, 1.0));

class _ShinePainter extends CustomPainter {
  const new(this.shine, this.light, this.strength);

  final Shine shine;
  final Offset light;
  final double strength;

  static const _rainbow = [
    Color(0x00FFFFFF),
    Color(0xFFFF6B6B),
    Color(0xFFFFD36B),
    Color(0xFF6BFF9E),
    Color(0xFF6BC8FF),
    Color(0xFFC56BFF),
    Color(0x00FFFFFF),
  ];
  static const _stops = [0.0, .2, .35, .5, .65, .8, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final card = Offset.zero & size;
    final art = Rect.fromLTWH(
      _art.left * size.width,
      _art.top * size.height,
      _art.width * size.width,
      _art.height * size.height,
    );
    final spot = Offset(light.dx * size.width, light.dy * size.height);
    canvas
      ..save()
      ..clipPath(_region(card, art));
    switch (shine) {
      case Shine.none:
        break;
      case Shine.holo || Shine.reverse:
        _rainbowBand(canvas, card, .55);
        _glare(canvas, card, spot, .5);
      case Shine.fullArt:
        _lines(canvas, card, .12);
        _rainbowBand(canvas, card, .5);
        _glare(canvas, card, spot, .45);
      case Shine.gold:
        _sparkles(canvas, card, spot, const Color(0xFFFFE7A0), 9, .9);
        _band(canvas, card, const [Color(0x00FFD86B), Color(0xFFFFD86B), Color(0xFFFFF2C2), Color(0x00FFD86B)], .5);
        _glare(canvas, card, spot, .4);
      case Shine.cosmos:
        _sparkles(canvas, art, spot, Colors.white, 7, 1);
        _rainbowBand(canvas, card, .4);
      case Shine.pokeBall || Shine.masterBall:
        _balls(canvas, card, shine == Shine.masterBall ? const Color(0xFFB49AE6) : Colors.white);
        _rainbowBand(canvas, card, .45);
        _glare(canvas, card, spot, .35);
    }
    canvas.restore();
  }

  /// La zone qui brille : l'illustration, le cadre seul, ou toute la carte.
  Path _region(Rect card, Rect art) => switch (shine) {
    Shine.holo || Shine.cosmos => Path()..addRect(art),
    Shine.reverse ||
    Shine.pokeBall ||
    Shine.masterBall => Path.combine(PathOperation.difference, Path()..addRect(card), Path()..addRect(art)),
    _ => Path()..addRect(card),
  };

  Paint _screen(double alpha) => Paint()
    ..blendMode = BlendMode.screen
    ..color = Colors.white.withValues(alpha: (alpha * strength).clamp(0, 1));

  void _band(Canvas canvas, Rect card, List<Color> colors, double alpha) {
    // Une bande diagonale qui glisse avec la lumière.
    final shift = (light.dx + light.dy - 1) * card.width;
    final from = card.topLeft + Offset(shift - card.width * .3, 0);
    final to = card.bottomRight + Offset(shift + card.width * .3, 0);
    final stops = [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)];
    canvas.drawRect(card, _screen(alpha)..shader = ui.Gradient.linear(from, to, colors, stops));
  }

  void _rainbowBand(Canvas canvas, Rect card, double alpha) {
    final shift = (light.dx + light.dy - 1) * card.width;
    final from = card.topLeft + Offset(shift - card.width * .3, 0);
    final to = card.bottomRight + Offset(shift + card.width * .3, 0);
    canvas.drawRect(card, _screen(alpha)..shader = ui.Gradient.linear(from, to, _rainbow, _stops));
  }

  void _glare(Canvas canvas, Rect card, Offset spot, double alpha) {
    final radius = card.shortestSide * .7;
    canvas.drawRect(
      card,
      _screen(alpha)..shader = ui.Gradient.radial(spot, radius, const [Color(0xCCFFFFFF), Color(0x00FFFFFF)]),
    );
  }

  void _lines(Canvas canvas, Rect card, double alpha) {
    final paint = _screen(alpha)..strokeWidth = 1.2;
    for (var x = -card.height; x < card.width; x += 6) {
      canvas.drawLine(Offset(x, card.bottom), Offset(x + card.height, card.top), paint);
    }
  }

  /// Des points qui scintillent plus fort près de la lumière, toujours aux mêmes places.
  void _sparkles(Canvas canvas, Rect area, Offset spot, Color color, double step, double alpha) {
    final random = math.Random(7);
    final reach = area.longestSide * .6;
    for (var y = area.top; y < area.bottom; y += step) {
      for (var x = area.left; x < area.right; x += step) {
        final at = Offset(x + random.nextDouble() * step, y + random.nextDouble() * step);
        final near = 1 - ((at - spot).distance / reach).clamp(0.0, 1.0);
        if (near <= 0) continue;
        canvas.drawCircle(
          at,
          .6 + random.nextDouble() * 1.2,
          _screen(alpha * near)..color = color.withValues(alpha: alpha * near * strength),
        );
      }
    }
  }

  void _balls(Canvas canvas, Rect card, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = color.withValues(alpha: .45 * strength);
    final step = card.width / 9;
    for (var y = card.top + step / 2; y < card.bottom; y += step) {
      for (var x = card.left + step / 2; x < card.right; x += step) {
        final c = Offset(x, y);
        canvas
          ..drawCircle(c, step * .3, paint)
          ..drawLine(c - Offset(step * .3, 0), c + Offset(step * .3, 0), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_ShinePainter old) => old.shine != shine || old.light != light || old.strength != strength;
}
