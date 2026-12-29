import 'package:material_ui/material_ui.dart';
import 'package:virtualbinder/domain/library.dart';
import 'package:virtualbinder/domain/text.dart';
import 'package:virtualbinder/theme/theme.dart';
import 'package:virtualbinder/widgets/card_picture.dart';
import 'package:virtualbinder/widgets/pocket.dart';

class ItemRow extends StatelessWidget {
  const new({required this.item, required this.onTap, this.detail, this.trailing, this.value, super.key});

  final Item item;

  /// Valeur actuelle d'un exemplaire, montrée à la place du prix payé quand elle est donnée.
  final double? value;
  final VoidCallback onTap;
  final String? detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: Sober.white,
      borderRadius: Sober.radius,
      child: InkWell(
        borderRadius: Sober.radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: 48,
                child: AspectRatio(
                  aspectRatio: cardRatio,
                  child: ClipRRect(
                    borderRadius: const BorderRadius.all(Radius.circular(4)),
                    child: CardPicture(item: item),
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      [
                        if (item.isObject) item.objectType else '${item.setName} ${item.number}'.trim(),
                        item.variant,
                        if (value != null)
                          'vaut ${euros(value!)}'
                        else if (item.price != null)
                          'payée ${euros(item.price!)}',
                      ].where((s) => s.isNotEmpty).join(', '),
                    ),
                    if (detail != null) Text(detail!, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    ),
  );
}
