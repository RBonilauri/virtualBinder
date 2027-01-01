import 'package:material_ui/material_ui.dart';

/// Une rangée de boutons qui prend toute la largeur : quand tous tiennent, chacun reçoit sa
/// largeur naturelle plus une part de la place libre, proportionnelle, pour qu'aucun texte
/// ne passe à la ligne ; sinon la rangée défile de côté. [trailing] (un « + ») garde sa taille.
class FillRow extends StatelessWidget {
  const new({
    required this.labels,
    required this.builder,
    this.trailing,
    this.trailingWidth = 48,
    this.spacing = 0,
    this.padding = 32,
    this.style,
    super.key,
  });

  /// Les textes des boutons, pour mesurer s'ils tiennent.
  final List<String> labels;
  final Widget Function(int index) builder;
  final Widget? trailing;
  final double trailingWidth;
  final double spacing;

  /// La place prise autour du texte dans un bouton.
  final double padding;

  /// Le style du texte des boutons, pour le mesurer juste.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = this.style ?? Theme.of(context).textTheme.titleSmall;
      final scaler = MediaQuery.textScalerOf(context);
      double width(String label) =>
          (TextPainter(
            text: TextSpan(text: label, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout()).width +
          padding;
      final widths = [for (final l in labels) width(l)];
      final needed =
          widths.fold<double>(0, (sum, w) => sum + w) +
          spacing * (labels.length - 1) +
          (trailing == null ? 0 : trailingWidth);
      final fits = needed <= box.maxWidth;
      final row = Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            if (fits) Expanded(flex: widths[i].round(), child: builder(i)) else builder(i),
          ],
          ?trailing,
        ],
      );
      return fits ? row : SingleChildScrollView(scrollDirection: Axis.horizontal, child: row);
    },
  );
}
