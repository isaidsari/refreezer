import 'package:material_ui/material_ui.dart';

/// Grid of colors to pick one from
Future<Color?> showColorDialog(BuildContext context,
        {required String title,
        required List<Color> colors,
        Color? selected}) =>
    showDialog<Color>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final color in colors)
                      _Swatch(color,
                          selected: color.toARGB32() == selected?.toARGB32()),
                  ],
                ),
              ),
            ));

class _Swatch extends StatelessWidget {
  final Color color;
  final bool selected;
  const _Swatch(this.color, {required this.selected});

  @override
  Widget build(BuildContext context) {
    final light = ThemeData.estimateBrightnessForColor(color) ==
        Brightness.light;
    return Material(
      color: color,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        autofocus: selected,
        onTap: () => Navigator.of(context).pop(color),
        child: SizedBox.square(
          dimension: 48,
          child: selected
              ? Icon(Icons.check, color: light ? Colors.black : Colors.white)
              : null,
        ),
      ),
    );
  }
}
