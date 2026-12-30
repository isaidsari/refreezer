import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../settings.dart';
import '../cached_image.dart';
import 'app_theme.dart';
import 'cover_palette.dart';

/// Colors of the playing track's cover, null when nothing is loaded
class PlayingCover extends ValueNotifier<CoverPalette?> {
  PlayingCover() : super(null);

  StreamSubscription? _sub;
  String? _url;

  static String? urlOf(MediaItem? item) =>
      item?.extras?['thumb'] ?? item?.artUri?.toString();

  void follow(Stream<MediaItem?> items) {
    _sub?.cancel();
    _sub = items.listen((item) async {
      final url = urlOf(item);
      if (url == _url) return;
      _url = url;
      if (url == null || url.isEmpty) {
        value = null;
        return;
      }
      CoverPalette? palette = imagesDatabase.knownPalette(url);
      if (palette != null) {
        value = palette;
        return;
      }
      try {
        palette = await imagesDatabase.getPalette(url);
      } catch (e) {
        //No connection, fall back to the primary color
        Logger.root.info('No colors for cover: $e');
      }
      if (url == _url) value = palette;
    });
  }

  @visibleForTesting
  void reset() {
    _sub?.cancel();
    _url = null;
    value = null;
  }
}

final PlayingCover playingCover = PlayingCover();

/// Paints everything below it in the colors of a cover. Does nothing when the
/// user turned cover colors off.
class CoverTheme extends StatefulWidget {
  final String? url;
  final Widget child;
  const CoverTheme({super.key, required this.url, required this.child});

  /// In the colors of the playing track
  static Widget playing({required Widget child}) =>
      ValueListenableBuilder<CoverPalette?>(
        valueListenable: playingCover,
        child: child,
        builder: (context, palette, child) =>
            _Painted(palette: palette, child: child!),
      );

  @override
  State<CoverTheme> createState() => _CoverThemeState();
}

class _CoverThemeState extends State<CoverTheme> {
  CoverPalette? _palette;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CoverTheme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load();
  }

  Future<void> _load() async {
    final url = widget.url;
    if (url == null || url.isEmpty) return;
    //Without a frame in other colors, when the cover was seen before
    _palette = imagesDatabase.knownPalette(url) ?? _palette;
    try {
      final palette = await imagesDatabase.getPalette(url);
      if (mounted && url == widget.url) setState(() => _palette = palette);
    } catch (_) {
      //Keep the colors of the app
    }
  }

  @override
  Widget build(BuildContext context) =>
      _Painted(palette: _palette, child: widget.child);
}

class _Painted extends StatelessWidget {
  final CoverPalette? palette;
  final Widget child;
  const _Painted({required this.palette, required this.child});

  @override
  Widget build(BuildContext context) {
    final app = Theme.of(context);
    final cover = palette;
    ThemeData theme = app;
    if (cover != null && settings.coverColors) {
      theme = buildTheme(settings, coverScheme(settings, cover));
      //Theme.of did this to the theme it fades from
      theme = ThemeData.localize(
        theme,
        theme.typography.geometryThemeFor(
          MaterialLocalizations.of(context).scriptCategory,
        ),
      );
    }
    return AnimatedTheme(
      duration: const Duration(milliseconds: 350),
      data: theme,
      child: child,
    );
  }
}
