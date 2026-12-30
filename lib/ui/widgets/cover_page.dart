import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../../translations.i18n.dart';
import '../cached_image.dart';
import '../theme/app_theme.dart';
import '../theme/cover_theme.dart';
import '../theme/look.dart';
import 'buttons.dart';
import 'cover.dart';
import 'image_viewer.dart';
import 'page.dart';

/// Page of an album, artist, playlist or show. The cover fills the top, fades
/// into the page and gives it its colors.
class CoverPage extends StatelessWidget {
  final String? cover;

  /// Small version of the cover, for the colors
  final String? thumb;
  final String title;

  /// Under the title: artist, year, length...
  final Widget? byline;
  final VoidCallback? onMenu;
  final List<Widget> slivers;
  final ScrollController? controller;

  const CoverPage({
    super.key,
    required this.cover,
    required this.thumb,
    required this.title,
    this.byline,
    this.onMenu,
    this.controller,
    required this.slivers,
  });

  @override
  Widget build(BuildContext context) => CoverTheme(
    url: thumb ?? cover,
    child: Builder(
      builder: (context) {
        final size = MediaQuery.sizeOf(context);
        final wide = size.width > size.height;
        final list = CustomScrollView(
          controller: controller,
          slivers: [
            _Header(
              cover: cover,
              title: title,
              byline: wide ? byline : null,
              onMenu: onMenu,
              wide: wide,
            ),
            SliverSafeArea(
              top: false,
              bottom: false,
              sliver: SliverMainAxisGroup(
                slivers: [
                  if (!wide && byline != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          context.look.margin,
                          10,
                          context.look.margin,
                          0,
                        ),
                        child: byline,
                      ),
                    ),
                  ...slivers,
                ],
              ),
            ),
            const BottomGap.sliver(),
          ],
        );
        return Scaffold(
          body: controller == null
              ? list
              : Scrollbar(
                  controller: controller,
                  interactive: true,
                  child: list,
                ),
        );
      },
    ),
  );
}

class _Header extends StatelessWidget {
  final String? cover;
  final String title;
  final Widget? byline;
  final VoidCallback? onMenu;
  final bool wide;
  const _Header({
    required this.cover,
    required this.title,
    required this.byline,
    required this.onMenu,
    required this.wide,
  });

  static const double _toolbar = 60;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final sides = MediaQuery.paddingOf(context);
    final top = sides.top;
    final c = context.colors;
    final expanded = wide
        ? math.max(210.0, size.height * .56)
        : math.min(size.width, size.height * .52);

    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: expanded - top,
      toolbarHeight: _toolbar,
      automaticallyImplyLeading: false,
      backgroundColor: c.surface,
      //Light icons over the picture, whatever the theme is
      systemOverlayStyle: systemBars(Brightness.dark).copyWith(
        systemNavigationBarIconBrightness: systemBars(c.brightness)
            .systemNavigationBarIconBrightness,
      ),
      flexibleSpace: LayoutBuilder(
        builder: (context, box) {
          final min = top + _toolbar;
          //1 = open, 0 = only the bar is left
          final open = ((box.maxHeight - min) / (expanded - min)).clamp(
            0.0,
            1.0,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              wide ? _wideContent(context, top) : _picture(context, open),
              //Bar, once the title scrolled into it
              IgnorePointer(
                child: Opacity(
                  opacity: ((.25 - open) / .25).clamp(0.0, 1.0),
                  child: ColoredBox(
                    color: c.primaryContainer,
                    child: Padding(
                      padding: EdgeInsets.only(top: top, left: 64, right: 64),
                      child: Center(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.titleLarge!.copyWith(
                            color: c.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: top + 8,
                left: 10 + sides.left,
                right: 10 + sides.right,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    OverlayButton(
                      Icons.arrow_back_rounded,
                      label: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    if (onMenu != null)
                      OverlayButton(
                        Icons.more_vert_rounded,
                        label: 'Options'.i18n,
                        onPressed: onMenu!,
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _image(BuildContext context, {required Widget child}) => Semantics(
    label: 'Album art'.i18n,
    image: true,
    child: GestureDetector(
      onTap: (cover ?? '').isEmpty
          ? null
          : () => ImageViewer.open(context, cover!),
      child: child,
    ),
  );

  Widget _picture(BuildContext context, double open) {
    final surface = context.colors.surface;
    final margin = context.look.margin;
    return Stack(
      fit: StackFit.expand,
      children: [
        _image(context, child: CachedImage(url: cover ?? '')),
        //Keeps the status bar readable and leads into the page
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: .35),
                  Colors.black.withValues(alpha: 0),
                  surface.withValues(alpha: 0),
                  surface.withValues(alpha: .72),
                  surface,
                ],
                stops: const [0, .24, .46, .82, .985],
              ),
            ),
          ),
        ),
        Positioned(
          left: margin,
          right: margin,
          bottom: 0,
          child: IgnorePointer(
            child: Opacity(
              opacity: ((open - .2) / .4).clamp(0.0, 1.0),
              child: _PageTitle(title),
            ),
          ),
        ),
      ],
    );
  }

  Widget _wideContent(BuildContext context, double top) {
    final surface = context.colors.surface;
    final margin = context.look.margin;
    return Stack(
      fit: StackFit.expand,
      children: [
        //A row of it would show under the fade
        if ((cover ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 1),
            child: ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: 40,
                  sigmaY: 40,
                  tileMode: TileMode.clamp,
                ),
                child: CachedImage(url: cover!),
              ),
            ),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                surface.withValues(alpha: .35),
                surface.withValues(alpha: .7),
                surface,
              ],
              stops: const [0, .5, .97],
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: OverflowBox(
            alignment: Alignment.bottomCenter,
            minHeight: 0,
            maxHeight: math.max(
              150,
              MediaQuery.sizeOf(context).height * .56 - top - 8,
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(margin + 56, 8, margin + 56, 0),
              child: Row(
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: _image(
                      context,
                      child: Cover(cover, radius: context.look.coverRadius - 6),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(child: _PageTitle(title)),
                        if (byline != null) ...[
                          const SizedBox(height: 10),
                          byline!,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Long titles get smaller letters instead of being cut
class _PageTitle extends StatelessWidget {
  final String title;
  const _PageTitle(this.title);

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final style = title.length <= 16
        ? texts.displaySmall
        : title.length <= 34
        ? texts.headlineLarge
        : texts.headlineSmall;
    return Semantics(
      header: true,
      child: Text(
        title,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    );
  }
}

/// Line under the title: who it's from and what it is
class Byline extends StatelessWidget {
  final String? picture;
  final String? name;
  final VoidCallback? onTap;
  final List<String> facts;
  const Byline({
    super.key,
    this.picture,
    this.name,
    this.onTap,
    required this.facts,
  });

  @override
  Widget build(BuildContext context) {
    final muted = context.texts.bodySmall!.copyWith(
      color: context.colors.onSurfaceVariant,
      fontSize: 13.5,
    );
    final line = facts.where((f) => f.isNotEmpty).join(' · ');
    if ((name ?? '').isEmpty) return Text(line, style: muted);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 4,
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if ((picture ?? '').isNotEmpty) ...[
                  Cover(picture, size: 28, circular: true),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Text(
                      name!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleMedium,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Text(line, style: muted),
      ],
    );
  }
}

/// The actions of a page, with shuffle and play at the end
class PageActions extends StatelessWidget {
  final List<Widget> actions;
  final VoidCallback? onShuffle;
  final VoidCallback? onPlay;
  const PageActions({
    super.key,
    required this.actions,
    this.onShuffle,
    this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final margin = context.look.margin;
    return Padding(
      padding: EdgeInsets.fromLTRB(margin - 8, 14, margin, 10),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: actions),
            ),
          ),
          if (onShuffle != null)
            IconButton(
              icon: Icon(Icons.shuffle_rounded, semanticLabel: 'Shuffle'.i18n),
              iconSize: 26,
              onPressed: onShuffle,
            ),
          if (onPlay != null) ...[
            const SizedBox(width: 8),
            PlayCircle(onPressed: onPlay, label: 'Play'.i18n),
          ],
        ],
      ),
    );
  }
}
