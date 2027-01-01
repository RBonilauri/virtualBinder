import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/theme/theme.dart';

/// Un bouton à choix, blanc ou encre selon qu'il est pris.
class Choice extends StatelessWidget {
  const new({required this.label, required this.selected, required this.onTap, this.onPaper = false, super.key});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Gris plutôt que blanc, pour les rangées posées sur le fond.
  final bool onPaper;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected
          ? Sober.ink
          : onPaper
          ? Sober.chip
          : Sober.white,
      borderRadius: Sober.radius,
      child: InkWell(
        borderRadius: Sober.radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                softWrap: false,
                style: Theme.of(context).textTheme.labelLarge!.copyWith(color: selected ? Sober.white : Sober.ink),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Un titre et ses choix, comme sur la maquette.
class ChoiceGroup<T> extends StatelessWidget {
  const new({
    required this.title,
    required this.values,
    required this.label,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final String title;
  final Iterable<T> values;
  final String Function(T) label;
  final bool Function(T) isSelected;
  final void Function(T) onTap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final v in values) Choice(label: label(v), selected: isSelected(v), onTap: () => onTap(v))],
      ),
    ],
  );
}
