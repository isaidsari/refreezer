import 'package:material_ui/material_ui.dart';

import '../theme/look.dart';

/// The one big play button of a page
class PlayCircle extends StatelessWidget {
  final VoidCallback? onPressed;
  final double size;
  final Widget? icon;
  final String? label;
  const PlayCircle({
    super.key,
    required this.onPressed,
    this.size = 60,
    this.icon,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: label,
      child: Material(
        color: onPressed == null
            ? c.onSurface.withValues(alpha: .12)
            : c.primary,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          focusColor: c.onPrimary.withValues(alpha: .3),
          child: SizedBox.square(
            dimension: size,
            child: IconTheme.merge(
              data: IconThemeData(color: c.onPrimary, size: size * .62),
              child: icon ?? const Icon(Icons.play_arrow_rounded),
            ),
          ),
        ),
      ),
    );
  }
}

/// Button that lies on a picture
class OverlayButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const OverlayButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, semanticLabel: label),
    style: IconButton.styleFrom(
      backgroundColor: Colors.black.withValues(alpha: .34),
      foregroundColor: Colors.white,
    ),
    onPressed: onPressed,
  );
}

/// Icon with a small text under it
class ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  const ActionButton(
    this.icon,
    this.label, {
    super.key,
    required this.onPressed,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, maxWidth: 92),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 26, color: selected ? c.primary : c.onSurface),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall!.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chip that is on or off
class PickChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final ValueChanged<bool> onSelected;
  const PickChip(
    this.label, {
    super.key,
    this.icon,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) => FilterChip(
    avatar: icon == null || selected ? null : Icon(icon),
    label: Text(
      label,
      style: TextStyle(color: selected ? context.colors.onPrimary : null),
    ),
    selected: selected,
    onSelected: onSelected,
  );
}
