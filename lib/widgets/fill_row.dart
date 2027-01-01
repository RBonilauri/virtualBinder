import 'package:material_ui/material_ui.dart';

/// Une rangée de boutons qui prend toute la largeur : chacun reçoit une part égale quand
/// tous tiennent, sinon la rangée défile de côté. [trailing] (un « + ») garde sa taille.
class FillRow extends StatelessWidget {
  const new({
    required this.labels,
    required this.builder,
    this.trailing,
    this.trailingWidth = 48,
    this.spacing = 0,
    this.padding = 32,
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

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final style = Theme.of(context).textTheme.titleSmall;
      final scaler = MediaQuery.textScalerOf(context);
      double width(String label) =>
          (TextPainter(
            text: TextSpan(text: label, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout()).width +
          padding;
      final needed =
          labels.fold<double>(0, (sum, l) => sum + width(l)) +
          spacing * (labels.length - 1) +
          (trailing == null ? 0 : trailingWidth);
      final fits = needed <= box.maxWidth;
      final row = Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) SizedBox(width: spacing),
            if (fits) Expanded(child: builder(i)) else builder(i),
          ],
          ?trailing,
        ],
      );
      return fits ? row : SingleChildScrollView(scrollDirection: Axis.horizontal, child: row);
    },
  );
}
