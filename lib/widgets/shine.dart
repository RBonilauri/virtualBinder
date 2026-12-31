import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:virtualbinder/domain/shine.dart';

/// Où se trouve l'illustration sur une carte, en moyenne (fraction de la largeur et de la hauteur).
const _art = Rect.fromLTWH(.075, .1, .85, .46);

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
    Color(0xFFFF7A7A),
    Color(0xFFFFE07A),
    Color(0xFF7AFFB0),
    Color(0xFF7AD0FF),
    Color(0xFFC88AFF),
    Color(0xFFFF7A7A),
  ];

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
    // Deux couches : les couleurs en « incrustation », qui teintent sans blanchir l'image, puis
    // l'éclat de la lumière en « superposition », discret. Chacune est fondue sur ses bords, pour
    // qu'un cadre d'illustration un peu décalé ne dessine pas un rectangle net.
    _layer(canvas, card, art, spot, BlendMode.overlay, () {
      switch (shine) {
        case Shine.none:
          break;
        case Shine.holo || Shine.reverse || Shine.cosmos || Shine.pokeBall || Shine.masterBall:
          _rainbowBands(canvas, card, .45);
        case Shine.fullArt:
          _lines(canvas, card, .18);
          _rainbowBands(canvas, card, .5);
        case Shine.gold:
          _goldBands(canvas, card, .6);
      }
    });
    _layer(canvas, card, art, spot, BlendMode.screen, () {
      switch (shine) {
        case Shine.none:
          break;
        case Shine.holo || Shine.reverse || Shine.fullArt:
          _glare(canvas, card, spot, .3);
        case Shine.gold:
          _sparkles(canvas, card, spot, const Color(0xFFFFE7A0), 9, .9);
          _glare(canvas, card, spot, .25);
        case Shine.cosmos:
          _sparkles(canvas, art, spot, Colors.white, 7, .9);
          _glare(canvas, card, spot, .2);
        case Shine.pokeBall || Shine.masterBall:
          _balls(canvas, card, shine == Shine.masterBall ? const Color(0xFFB49AE6) : Colors.white);
          _glare(canvas, card, spot, .2);
      }
    });
  }

  /// Dessine [draw] dans une couche mélangée à l'image par [blend], gardée seulement dans sa
  /// zone (illustration, cadre ou toute la carte), avec des bords fondus.
  void _layer(Canvas canvas, Rect card, Rect art, Offset spot, BlendMode blend, void Function() draw) {
    canvas.saveLayer(card, Paint()..blendMode = blend);
    draw();
    // Plus fort près de la lumière, jamais tout à fait éteint ailleurs.
    canvas.drawRect(
      card,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(spot, card.longestSide * .75, const [Color(0xFFFFFFFF), Color(0x40FFFFFF)]),
    );
    switch (shine) {
      case Shine.holo || Shine.cosmos:
        _softRect(canvas, card, art, BlendMode.dstIn);
      case Shine.reverse || Shine.pokeBall || Shine.masterBall:
        _softRect(canvas, card, art, BlendMode.dstOut);
      case Shine.none || Shine.fullArt || Shine.gold:
        break;
    }
    canvas.restore();
  }

  /// Garde ([BlendMode.dstIn]) ou retire ([BlendMode.dstOut]) le rectangle [art] de la couche
  /// en cours, avec un fondu de quelques points sur ses bords.
  void _softRect(Canvas canvas, Rect card, Rect art, BlendMode mode) {
    final fade = card.shortestSide * .05;
    List<double> stops(double length) => [0, fade / length, 1 - fade / length, 1];
    const ramp = [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)];
    final outer = art.inflate(fade / 2);
    canvas
      ..saveLayer(card, Paint()..blendMode = mode)
      ..drawRect(card, Paint()..color = const Color(0xFFFFFFFF))
      ..drawRect(
        card,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(outer.centerLeft, outer.centerRight, ramp, stops(outer.width)),
      )
      ..drawRect(
        card,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(outer.topCenter, outer.bottomCenter, ramp, stops(outer.height)),
      )
      ..restore();
  }

  double _alpha(double alpha) => (alpha * strength).clamp(0.0, 1.0);

  /// Des bandes arc-en-ciel en diagonale, répétées, qui glissent avec la lumière.
  void _rainbowBands(Canvas canvas, Rect card, double alpha) {
    final period = card.width * .7;
    final shift = (light.dx * .8 + light.dy * .4) * period * 2;
    final from = card.topLeft + Offset(shift, 0);
    final to = from + Offset(period, period * .6);
    canvas.drawRect(
      card,
      Paint()
        ..color = Colors.white.withValues(alpha: _alpha(alpha))
        ..shader = ui.Gradient.linear(
          from,
          to,
          [for (final c in _rainbow) c.withValues(alpha: _alpha(alpha))],
          [for (var i = 0; i < _rainbow.length; i++) i / (_rainbow.length - 1)],
          TileMode.mirror,
        ),
    );
  }

  void _goldBands(Canvas canvas, Rect card, double alpha) {
    final period = card.width * .8;
    final shift = (light.dx + light.dy * .5) * period * 2;
    final from = card.topLeft + Offset(shift, 0);
    canvas.drawRect(
      card,
      Paint()
        ..shader = ui.Gradient.linear(
          from,
          from + Offset(period, period * .6),
          [
            const Color(0xFFB8860B).withValues(alpha: _alpha(alpha)),
            const Color(0xFFFFF2C2).withValues(alpha: _alpha(alpha)),
            const Color(0xFFD4A017).withValues(alpha: _alpha(alpha)),
          ],
          const [0, .5, 1],
          TileMode.mirror,
        ),
    );
  }

  /// L'éclat de la lumière : une tache douce, jamais un voile sur toute la carte.
  void _glare(Canvas canvas, Rect card, Offset spot, double alpha) {
    canvas.drawRect(
      card,
      Paint()
        ..shader = ui.Gradient.radial(spot, card.shortestSide * .45, [
          Colors.white.withValues(alpha: _alpha(alpha)),
          Colors.white.withValues(alpha: 0),
        ]),
    );
  }

  void _lines(Canvas canvas, Rect card, double alpha) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: _alpha(alpha))
      ..strokeWidth = 1;
    for (var x = -card.height; x < card.width; x += 5) {
      canvas.drawLine(Offset(x, card.bottom), Offset(x + card.height, card.top), paint);
    }
  }

  /// Des points qui scintillent plus fort près de la lumière, toujours aux mêmes places.
  void _sparkles(Canvas canvas, Rect area, Offset spot, Color color, double step, double alpha) {
    final random = math.Random(7);
    final reach = area.longestSide * .5;
    for (var y = area.top; y < area.bottom; y += step) {
      for (var x = area.left; x < area.right; x += step) {
        final at = Offset(x + random.nextDouble() * step, y + random.nextDouble() * step);
        final size = .5 + random.nextDouble();
        final near = 1 - ((at - spot).distance / reach).clamp(0.0, 1.0);
        if (near <= 0) continue;
        canvas.drawCircle(at, size, Paint()..color = color.withValues(alpha: _alpha(alpha * near)));
      }
    }
  }

  void _balls(Canvas canvas, Rect card, Color color) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: _alpha(.3));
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
