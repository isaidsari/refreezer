import 'package:material_ui/material_ui.dart';

import 'theme/look.dart';

/// Icon on a soft tinted square, at the start of a row
class LeadingIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  const LeadingIcon(this.icon, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 40,
      height: 40,
      decoration: ShapeDecoration(
        color: color?.withValues(alpha: .2) ?? c.secondaryContainer,
        shape: rounded(12),
      ),
      child: Icon(icon, size: 22, color: color ?? c.onSecondaryContainer),
    );
  }
}

class FreezerAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;

  const FreezerAppBar(
    this.title, {
    super.key,
    this.actions = const [],
    this.bottom,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(60 + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppBar(
      toolbarHeight: 60,
      titleSpacing: Navigator.of(context).canPop() ? 4 : context.look.margin,
      backgroundColor: WidgetStateColor.resolveWith(
        (s) => s.contains(WidgetState.scrolledUnder)
            ? c.surfaceContainer
            : c.surface,
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: actions,
      bottom: bottom,
    );
  }
}

class FreezerDivider extends StatelessWidget {
  const FreezerDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(indent: context.look.margin, endIndent: context.look.margin);
}
