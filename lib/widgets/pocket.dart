import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/shine.dart';

/// Une carte se tient en 63 × 88 mm.
const cardRatio = 63 / 88;

/// Une case du classeur : en couleur si la carte est là, estompée au panier, vide si elle manque.
class Pocket extends StatelessWidget {
  const new({
    required this.item,
    required this.onTap,
    this.value,
    this.shine = Shine.none,
    this.number = '',
    super.key,
  });

  final Item item;
  final VoidCallback onTap;

  /// Ce que vaut aujourd'hui un exemplaire, son état compris. Null : pas de prix fiable.
  final double? value;

  /// Un éclat fixe et léger : animé, il ralentirait le défilement du classeur.
  final Shine shine;

  /// Le numéro tel qu'imprimé sur la carte (« 73/111 »), voir `numberLabel`.
  final String number;

  @override
  Widget build(BuildContext context) {
    final owned = item.status == Status.owned;
    final text = Theme.of(context).textTheme;
    final where = item.isObject ? item.objectType : number;
    final status = switch (item.status) {
      Status.owned => null,
      Status.basket => 'au panier',
      Status.wanted => 'cherchée',
      Status.missing => 'manquante',
    };
    final badge = [
      if (!item.isObject && item.variant.isNotEmpty && fold(item.variant) != 'normale') item.variant,
      if (item.quantity > 1) '× ${item.quantity}',
    ].join(' · ');
    final meta = [
      if (where.isNotEmpty) where,
      if (status != null) status else if (value != null) euros(value!),
    ].join(' · ');
    return Semantics(
      button: true,
      label: [
        item.name,
        item.variant,
        where,
        item.status.label,
        if (value != null) 'vaut ${euros(value!)}',
      ].where((s) => s.isNotEmpty).join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AspectRatio(
              aspectRatio: cardRatio,
              child: ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(6)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (owned) ...[
                      CardPicture(item: item),
                      if (shine != Shine.none) ShineLayer(shine: shine, strength: .5),
                    ] else ...[
                      const ColoredBox(color: Sober.pocket),
                      Opacity(
                        opacity: item.status == Status.basket ? .5 : .18,
                        child: CardPicture(item: item),
                      ),
                      const CustomPaint(painter: _Dashes()),
                    ],
                    if (badge.isNotEmpty)
                      Positioned(
                        left: 5,
                        right: 5,
                        bottom: 5,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 6),
                            decoration: BoxDecoration(
                              color: item.status == Status.basket ? Sober.basket : Sober.white.withValues(alpha: .92),
                              borderRadius: const BorderRadius.all(Radius.circular(4)),
                            ),
                            child: Text(
                              badge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Sober.ink),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall!.copyWith(color: Sober.ink, fontWeight: FontWeight.w600, height: 1.15),
            ),
            if (meta.isNotEmpty)
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall!.copyWith(fontSize: 13, height: 1.2),
              ),
          ],
        ),
      ),
    );
  }
}

/// Hauteur d'une case pour une largeur donnée, texte compris.
double pocketHeight(BuildContext context, double width) {
  double line(double size) => MediaQuery.textScalerOf(context).scale(size) * 1.25;
  return width / cardRatio + 5 + line(14) + line(13) + 4;
}

class _Dashes extends CustomPainter {
  const new();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Sober.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final edge = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(5)));
    for (final metric in edge.computeMetrics()) {
      for (var at = 0.0; at < metric.length; at += 10) {
        canvas.drawPath(metric.extractPath(at, at + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => false;
}
