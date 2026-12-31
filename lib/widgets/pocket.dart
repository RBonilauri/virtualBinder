import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/shine.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/shine.dart';

/// Une carte se tient en 63 × 88 mm.
const cardRatio = 63 / 88;

/// Une pochette : en couleur si la carte est là, estompée au panier, vide si elle manque.
class Pocket extends StatelessWidget {
  const new({required this.item, required this.onTap, this.value, this.shine = Shine.none, super.key});

  /// Un éclat fixe et léger : animé, il ralentirait le défilement du classeur.
  final Shine shine;

  final Item item;
  final VoidCallback onTap;

  /// Ce que vaut aujourd'hui un exemplaire, son état compris. Null : pas de prix fiable.
  final double? value;

  @override
  Widget build(BuildContext context) {
    final owned = item.status == Status.owned;
    final text = Theme.of(context).textTheme;
    final where = item.isObject ? item.objectType : (item.ref.isEmpty ? item.number : item.ref);
    final tag = switch (item.status) {
      Status.owned => item.quantity > 1 ? '× ${item.quantity}' : null,
      Status.basket => 'Au panier',
      Status.wanted => 'Cherchée',
      Status.missing => 'Manquante',
    };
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
      child: Material(
        color: Sober.pocket,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        child: InkWell(
          onTap: onTap,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AspectRatio(
                  aspectRatio: cardRatio,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(5)),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (owned) ...[
                          CardPicture(item: item),
                          if (shine != Shine.none) ShineLayer(shine: shine, strength: .5),
                        ] else ...[
                          Opacity(
                            opacity: item.status == Status.basket ? .45 : .16,
                            child: CardPicture(item: item),
                          ),
                          const CustomPaint(painter: _Dashes()),
                        ],
                        if (tag != null)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 2),
                              color: item.status == Status.basket ? Sober.basket : Sober.chip,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(tag, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall!.copyWith(color: Sober.ink, fontWeight: FontWeight.w600, height: 1.15),
                ),
                const SizedBox(height: 2),
                Row(
                  spacing: 4,
                  children: [
                    Expanded(
                      child: Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small(text)),
                    ),
                    if (value != null)
                      Flexible(
                        flex: 2,
                        child: Text(euros(value!), maxLines: 1, overflow: TextOverflow.ellipsis, style: _small(text)),
                      ),
                  ],
                ),
                if (item.variant.isNotEmpty)
                  Text(item.variant, maxLines: 1, overflow: TextOverflow.ellipsis, style: _small(text)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  TextStyle _small(TextTheme text) => text.bodySmall!.copyWith(fontSize: 13, height: 1.2);
}

/// Hauteur d'une pochette pour une largeur donnée, texte compris.
double pocketHeight(BuildContext context, double width) {
  double line(double size) => MediaQuery.textScalerOf(context).scale(size) * 1.25;
  return 10 + (width - 10) / cardRatio + 8 + line(14) + line(13) * 2 + 4;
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
