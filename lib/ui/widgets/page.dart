import 'package:material_ui/material_ui.dart';

import '../../translations.i18n.dart';
import '../downloads_screen.dart';
import '../settings_screen.dart';
import '../theme/look.dart';

/// Push a page on the navigator around [context]
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

/// Page of one of the tabs: big title that stays, light of the playing cover
/// behind it
class RootPage extends StatelessWidget {
  final String title;
  final List<Widget> slivers;
  const RootPage({super.key, required this.title, required this.slivers});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 340,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    c.primaryContainer,
                    c.primaryContainer.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
          SideSafe(
            child: CustomScrollView(
              key: PageStorageKey(title),
              slivers: [
                SliverAppBar(
                  pinned: true,
                  automaticallyImplyLeading: false,
                  toolbarHeight: 68,
                  titleSpacing: context.look.margin,
                  title: Text(title, style: context.texts.headlineLarge),
                  backgroundColor: WidgetStateColor.resolveWith(
                    (s) => s.contains(WidgetState.scrolledUnder)
                        ? c.surfaceContainer
                        : c.surfaceContainer.withValues(alpha: 0),
                  ),
                  actions: [
                    IconButton(
                      icon: Icon(
                        Icons.download_rounded,
                        semanticLabel: 'Downloads'.i18n,
                      ),
                      onPressed: () =>
                          openPage(context, const DownloadsScreen()),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.settings_rounded,
                        semanticLabel: 'Settings'.i18n,
                      ),
                      onPressed: () =>
                          openPage(context, const SettingsScreen()),
                    ),
                  ],
                ),
                ...slivers,
                const BottomGap.sliver(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps a page away from the camera when the phone lies on its side
class SideSafe extends StatelessWidget {
  final Widget child;
  const SideSafe({super.key, required this.child});

  @override
  Widget build(BuildContext context) =>
      SafeArea(top: false, bottom: false, child: child);
}

/// Room for the mini player and the navigation bar, which lie over the page
class BottomGap extends StatelessWidget {
  final bool _sliver;
  const BottomGap({super.key}) : _sliver = false;
  const BottomGap.sliver({super.key}) : _sliver = true;

  static double of(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + 16;

  @override
  Widget build(BuildContext context) {
    final gap = SizedBox(height: of(context));
    return _sliver ? SliverToBoxAdapter(child: gap) : gap;
  }
}

/// Title above a part of a page, with a way to see everything when [onMore]
/// is given
class SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  final String? moreLabel;
  final Widget? trailing;
  final double top;

  const SectionTitle(
    this.title, {
    super.key,
    this.onMore,
    this.moreLabel,
    this.trailing,
    this.top = 20,
  });

  @override
  Widget build(BuildContext context) {
    final margin = context.look.margin;
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Semantics(
        header: true,
        button: onMore != null,
        hint: onMore == null ? null : (moreLabel ?? 'Show more'.i18n),
        child: InkWell(
          onTap: onMore,
          child: Padding(
            padding: EdgeInsets.fromLTRB(margin, 6, margin - 8, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleLarge,
                  ),
                ),
                ?trailing,
                if (onMore != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: context.colors.onSurfaceVariant,
                  )
                else
                  const SizedBox(height: 24, width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cards next to each other
class CardRow extends StatelessWidget {
  final List<Widget> children;
  const CardRow({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final margin = context.look.margin;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: margin - 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final child in children)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7),
              child: child,
            ),
        ],
      ),
    );
  }
}

/// Row of a list that leads to the whole list
class ShowAllTile extends StatelessWidget {
  final String title;
  final VoidCallback onTap;
  const ShowAllTile(this.title, {super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(
      title,
      style: context.texts.labelLarge!.copyWith(color: context.colors.primary),
    ),
    trailing: Icon(Icons.arrow_forward_rounded, color: context.colors.primary),
    onTap: onTap,
  );
}

/// "11 songs" in the language of the app
String tracksCount(int n) {
  final template = '%s tracks'.i18n;
  //Not translated: number and the word for tracks
  if (template == '%s tracks' && 'Tracks'.i18n != 'Tracks') {
    return '$n ' + 'Tracks'.i18n;
  }
  return template.replaceFirst('%s', '$n');
}
