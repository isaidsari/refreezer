import 'package:material_ui/material_ui.dart';

import '../theme/look.dart';
import 'page.dart';

/// Rows that belong together, on one rounded surface
class Group extends StatelessWidget {
  final String? title;
  final List<Widget> children;
  const Group({super.key, this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(look.margin - 6, 0, look.margin - 6, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Semantics(
                header: true,
                child: Text(
                  title!,
                  style: context.texts.labelMedium!.copyWith(color: c.primary),
                ),
              ),
            ),
          Material(
            color: c.surfaceContainerLow,
            shape: rounded(look.groupRadius),
            clipBehavior: Clip.antiAlias,
            child: ListTileTheme.merge(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(children: children),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Page made of groups
class GroupPage extends StatelessWidget {
  final PreferredSizeWidget appBar;
  final List<Widget> children;
  final Widget? floatingActionButton;
  const GroupPage({
    super.key,
    required this.appBar,
    required this.children,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: appBar,
    floatingActionButton: floatingActionButton,
    body: SideSafe(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: EdgeInsets.only(top: 6, bottom: BottomGap.of(context)),
            children: children,
          ),
        ),
      ),
    ),
  );
}

/// Pick one of a few, in a dialog
Future<T?> showChoices<T>(
  BuildContext context, {
  required String title,
  required List<(T, String)> choices,
  T? selected,
  String? note,
}) => showDialog<T>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
    content: SizedBox(
      width: 360,
      child: ListView(
        shrinkWrap: true,
        children: [
          if (note != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(note),
            ),
          for (final (value, name) in choices)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(name),
              selected: value == selected,
              trailing: value == selected
                  ? Icon(Icons.check_rounded, color: context.colors.primary)
                  : null,
              onTap: () => Navigator.of(context).pop(value),
            ),
        ],
      ),
    ),
  ),
);

/// Setting that is on or off
class SwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const SwitchRow(
    this.title, {
    super.key,
    this.subtitle,
    required this.icon,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    secondary: Icon(icon),
    value: value,
    onChanged: onChanged,
  );
}

/// Setting that opens something
class LinkRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  LinkRow(
    this.title, {
    super.key,
    this.subtitle,
    required IconData icon,
    this.trailing,
    required this.onTap,
  }) : leading = Icon(icon);
  const LinkRow.page(
    this.title, {
    super.key,
    this.subtitle,
    required this.leading,
    this.trailing = const Icon(Icons.chevron_right_rounded),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    leading: leading,
    trailing: trailing,
    onTap: onTap,
  );
}
