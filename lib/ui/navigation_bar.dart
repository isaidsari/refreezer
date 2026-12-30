import 'package:material_ui/material_ui.dart';

import '../translations.i18n.dart';
import 'player_bar.dart';
import 'theme/look.dart';

/// Mini player and the three tabs. Lies over the page, which fades out under
/// it. On a wide screen both share one line.
class MainNavigationBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelected;
  const MainNavigationBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final surface = context.colors.surface;
    final wide = MediaQuery.orientationOf(context) == Orientation.landscape;
    final tabs = _Tabs(selected: selected, onSelected: onSelected);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            surface.withValues(alpha: 0),
            surface.withValues(alpha: .9),
            surface,
          ],
          stops: wide ? const [0, .2, .4] : const [0, .3, .55],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: wide
                ? Row(
                    children: [
                      const Expanded(child: PlayerBar()),
                      SizedBox(width: 280, child: tabs),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [const PlayerBar(), tabs],
                  ),
          ),
        ),
      ),
    );
  }
}

class _Tabs extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelected;
  const _Tabs({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, (icon, label)) in [
        (Icons.home_rounded, 'Home'.i18n),
        (Icons.search_rounded, 'Search'.i18n),
        (Icons.library_music_rounded, 'Library'.i18n),
      ].indexed)
        Expanded(child: _tab(context, i, icon, label)),
    ],
  );

  Widget _tab(BuildContext context, int i, IconData icon, String label) {
    final on = i == selected;
    final c = context.colors;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onSelected(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: on ? 1 : .92,
                duration: const Duration(milliseconds: 200),
                child: Icon(
                  icon,
                  size: 26,
                  color: on ? c.onSurface : c.onSurface.withValues(alpha: .55),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelSmall!.copyWith(
                  color: on ? c.onSurface : c.onSurface.withValues(alpha: .65),
                  fontWeight: on ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
