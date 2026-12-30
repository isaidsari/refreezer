import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:audio_service/audio_service.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get_it/get_it.dart';
import 'package:just_audio/just_audio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rxdart/rxdart.dart';

import '../api/cache.dart';
import '../api/deezer.dart';
import '../api/definitions.dart';
import '../api/download.dart';
import '../fonts/refreezer_icons.dart';
import '../service/audio_service.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../utils/navigator_keys.dart';
import 'cached_image.dart';
import 'details_screens.dart';
import 'elements.dart';
import 'lyrics.dart';
import 'menu.dart';
import 'player_bar.dart';
import 'settings_screen.dart';
import 'theme/cover_theme.dart';
import 'theme/look.dart';
import 'tiles.dart';
import 'widgets/cover.dart';
import 'widgets/image_viewer.dart';
import 'widgets/page.dart';
import 'widgets/scrolling_text.dart';
import 'widgets/states.dart';

/// Slides the player over the app. It follows the finger when dragged down.
class PlayerRoute extends PageRoute<void> {
  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 380);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 280);

  bool _dragging = false;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => const PlayerScreen();

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => SlideTransition(
    position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(
      _dragging
          ? animation
          : CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            ),
    ),
    child: child,
  );

  void dragStart() {
    if (!isCurrent || controller!.status != AnimationStatus.completed) return;
    _dragging = true;
    navigator!.didStartUserGesture();
  }

  /// [part] of the height of the screen
  void dragUpdate(double part) {
    if (_dragging) controller!.value -= part;
  }

  void dragEnd(double velocity) {
    if (!_dragging) return;
    final close = velocity > 700 || (velocity > -200 && controller!.value < .7);
    final nav = navigator!;
    if (close) {
      nav.pop();
    } else {
      controller!.animateTo(
        1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    }
    void done() {
      _dragging = false;
      nav.didStopUserGesture();
    }

    if (!controller!.isAnimating) return done();
    late final AnimationStatusListener listener;
    listener = (status) {
      if (status.isAnimating) return;
      controller?.removeStatusListener(listener);
      done();
    };
    controller!.addStatusListener(listener);
  }
}

class PlayerScreen extends StatelessWidget {
  const PlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final handler = GetIt.I<AudioPlayerHandler>();
    final route = ModalRoute.of(context);
    final height = MediaQuery.sizeOf(context).height;
    Widget body = CoverTheme.playing(
      child: Builder(
        builder: (context) => Scaffold(
          body: Stack(
            children: [
              const Positioned.fill(child: PlayerBackground()),
              SafeArea(
                child: StreamBuilder<MediaItem?>(
                  stream: handler.mediaItem,
                  initialData: handler.mediaItem.value,
                  builder: (context, snapshot) {
                    //When disconnected
                    final item = snapshot.data;
                    if (item == null) return const Loading();
                    return OrientationBuilder(
                      builder: (context, orientation) =>
                          orientation == Orientation.landscape
                          ? PlayerLandscape(item)
                          : PlayerPortrait(item),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (route is PlayerRoute) {
      body = GestureDetector(
        onVerticalDragStart: (_) => route.dragStart(),
        onVerticalDragUpdate: (d) =>
            route.dragUpdate((d.primaryDelta ?? 0) / height),
        onVerticalDragEnd: (d) => route.dragEnd(d.primaryVelocity ?? 0),
        onVerticalDragCancel: () => route.dragEnd(0),
        child: body,
      );
    }
    return body;
  }
}

/// Blurred cover, light in the colors of the cover, or plain, as set in the
/// appearance settings
class PlayerBackground extends StatelessWidget {
  const PlayerBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final dark = c.brightness == Brightness.dark;
    if (settings.blurPlayerBackground) {
      final handler = GetIt.I<AudioPlayerHandler>();
      return StreamBuilder<MediaItem?>(
        stream: handler.mediaItem,
        initialData: handler.mediaItem.value,
        builder: (context, snapshot) {
          final url = PlayingCover.urlOf(snapshot.data) ?? '';
          return RepaintBoundary(
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 500),
                  child: url.isEmpty
                      ? const SizedBox.expand()
                      : SizedBox.expand(
                          key: ValueKey(url),
                          child: ImageFiltered(
                            imageFilter: ImageFilter.blur(
                              sigmaX: 60,
                              sigmaY: 60,
                              tileMode: TileMode.clamp,
                            ),
                            child: Image(
                              image: ResizeImage(coverProvider(url), width: 96),
                              fit: BoxFit.cover,
                              errorBuilder: (context, e, st) =>
                                  const SizedBox.expand(),
                            ),
                          ),
                        ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        c.surface.withValues(alpha: dark ? .25 : .5),
                        c.surface.withValues(alpha: dark ? .55 : .7),
                        c.surface.withValues(alpha: .85),
                      ],
                      stops: const [0, .6, 1],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }
    if (settings.colorGradientBackground) {
      return Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  c.primaryContainer,
                  Color.lerp(c.primaryContainer, c.surface, .55)!,
                  c.surface,
                ],
                stops: const [0, .45, .85],
              ),
            ),
          ),
          //A little of the accent, where light would come from
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(1.1, -.45),
                radius: .95,
                colors: [
                  c.primary.withValues(alpha: dark ? .26 : .2),
                  c.primary.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ],
      );
    }
    return const SizedBox.expand();
  }
}

class PlayerPortrait extends StatelessWidget {
  final MediaItem item;
  const PlayerPortrait(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    //Short screens (split screen, small phones) get tighter
    final small = size.height < 680;
    const side = EdgeInsets.symmetric(horizontal: 24);
    return Column(
      children: [
        const PlayerTopBar(),
        const Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: BigAlbumArt(),
          ),
        ),
        SizedBox(height: small ? 4 : 14),
        Padding(
          padding: side,
          child: Row(
            children: [
              Expanded(child: PlayerTitle(item, large: !small)),
              const SizedBox(width: 12),
              FavoriteButton(item, size: 30),
            ],
          ),
        ),
        SizedBox(height: small ? 2 : 12),
        const SeekBar(),
        SizedBox(height: small ? 0 : 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: PlaybackControls(
            item,
            circle: (size.width * .2).clamp(60, small ? 66 : 88),
          ),
        ),
        SizedBox(height: small ? 2 : 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: PlayerActions(item),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class PlayerLandscape extends StatelessWidget {
  final MediaItem item;
  const PlayerLandscape(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final tall = MediaQuery.sizeOf(context).height > 480;
    return Row(
      children: [
        const Expanded(
          flex: 9,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: BigAlbumArt(),
          ),
        ),
        Expanded(
          flex: 11,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              const PlayerTopBar(dense: true),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Expanded(child: PlayerTitle(item, large: tall)),
                    const SizedBox(width: 12),
                    FavoriteButton(item, size: 28),
                  ],
                ),
              ),
              const SeekBar(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: PlaybackControls(item, circle: tall ? 80 : 60),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: PlayerActions(item),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }
}

/// Close, where the music comes from, queue
class PlayerTopBar extends StatelessWidget {
  final bool dense;
  const PlayerTopBar({super.key, this.dense = false});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final source = GetIt.I<AudioPlayerHandler>().queueSource?.text ?? '';
    final from = 'Playing from:'.i18n;
    return Padding(
      padding: EdgeInsets.fromLTRB(8, dense ? 0 : 6, 8, 0),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              semanticLabel: MaterialLocalizations.of(context)
                  .closeButtonTooltip,
            ),
            iconSize: 32,
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: source.isEmpty
                ? const SizedBox.shrink()
                : Column(
                    children: [
                      Text(
                        from.endsWith(':')
                            ? from.substring(0, from.length - 1)
                            : from,
                        style: context.texts.labelSmall!.copyWith(
                          color: c.onSurface.withValues(alpha: .75),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.titleSmall,
                      ),
                    ],
                  ),
          ),
          IconButton(
            icon: Icon(Icons.queue_music_rounded, semanticLabel: 'Queue'.i18n),
            iconSize: 28,
            onPressed: () => openPage(context, const QueueScreen()),
          ),
        ],
      ),
    );
  }
}

class PlayerTitle extends StatelessWidget {
  final MediaItem item;
  final bool large;
  const PlayerTitle(this.item, {super.key, this.large = true});

  @override
  Widget build(BuildContext context) {
    final style = large
        ? context.texts.headlineMedium!
        : context.texts.headlineSmall!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ScrollingText(item.displayTitle ?? '', style: style),
        InkWell(
          onTap: () => openNowPlayingArtist(context),
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              item.displaySubtitle ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.bodyLarge!.copyWith(
                fontSize: 17,
                color: context.colors.primary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class FavoriteButton extends StatefulWidget {
  final MediaItem item;
  final double size;
  const FavoriteButton(this.item, {super.key, required this.size});

  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  bool get _favorite =>
      cache.checkTrackFavorite(Track.fromMediaItem(widget.item));

  Future _toggle() async {
    cache.libraryTracks ??= [];
    final id = widget.item.id;
    if (_favorite) {
      //Remove from library
      setState(() => cache.libraryTracks?.remove(id));
      await deezerAPI.removeFavorite(id);
    } else {
      //Add
      setState(() => cache.libraryTracks?.add(id));
      await deezerAPI.addFavoriteTrack(id);
    }
    await cache.save();
  }

  @override
  Widget build(BuildContext context) {
    final favorite = _favorite;
    return IconButton(
      iconSize: widget.size,
      isSelected: favorite,
      onPressed: _toggle,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: Tween(begin: .6, end: 1.0).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          ),
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: Icon(
          favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey(favorite),
          color: favorite ? context.colors.primary : context.colors.onSurface,
          semanticLabel: favorite ? 'Unlove'.i18n : 'Love'.i18n,
        ),
      ),
    );
  }
}

/// Dislike, previous, play, next, repeat
class PlaybackControls extends StatelessWidget {
  final MediaItem item;
  final double circle;
  const PlaybackControls(this.item, {super.key, required this.circle});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final handler = GetIt.I<AudioPlayerHandler>();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          iconSize: 26,
          icon: Icon(
            Icons.sentiment_very_dissatisfied_rounded,
            color: c.onSurface.withValues(alpha: .8),
            semanticLabel: 'Dislike'.i18n,
          ),
          onPressed: () async {
            await deezerAPI.dislikeTrack(item.id);
            if (handler.queueState.hasNext) handler.skipToNext();
          },
        ),
        PrevNextButton(circle * .56, prev: true),
        IconTheme.merge(
          data: IconThemeData(color: c.onPrimary),
          child: PlayPauseButton(
            circle * .52,
            background: c.primary,
            circle: circle,
          ),
        ),
        PrevNextButton(circle * .56),
        const RepeatButton(26),
      ],
    );
  }
}

/// Lyrics, download, quality, menu
class PlayerActions extends StatelessWidget {
  final MediaItem item;
  const PlayerActions(this.item, {super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      LyricsIconButton(item),
      IconButton(
        iconSize: 26,
        icon: Icon(Icons.download_rounded, semanticLabel: 'Download'.i18n),
        onPressed: () async {
          if (await downloadManager.addOfflineTrack(
                Track.fromMediaItem(item),
                private: false,
                isSingleton: true,
              ) !=
              false) {
            Fluttertoast.showToast(
              msg: 'Downloads added!'.i18n,
              gravity: ToastGravity.BOTTOM,
              toastLength: Toast.LENGTH_SHORT,
            );
          }
        },
      ),
      const QualityInfoWidget(),
      PlayerMenuButton(item),
    ],
  );
}

class QualityInfoWidget extends StatefulWidget {
  const QualityInfoWidget({super.key});

  @override
  _QualityInfoWidgetState createState() => _QualityInfoWidgetState();
}

class _QualityInfoWidgetState extends State<QualityInfoWidget> {
  AudioPlayerHandler audioHandler = GetIt.I<AudioPlayerHandler>();
  String value = '';
  StreamSubscription? streamSubscription;

  //Load data from native
  void _load() async {
    if (audioHandler.mediaItem.value == null) return;
    Map? data = await DownloadManager.platform.invokeMethod('getStreamInfo', {
      'id': audioHandler.mediaItem.value!.id,
    });
    //N/A
    if (data == null) {
      if (mounted) setState(() => value = '');
      //If not shown, try again later
      if (audioHandler.mediaItem.value?.extras?['show'] == null) {
        Future.delayed(const Duration(milliseconds: 200), _load);
      }

      return;
    }
    //Update
    StreamQualityInfo info = StreamQualityInfo.fromJson(data);
    if (mounted) {
      setState(() {
        value =
            '${info.format} ${info.bitrate(audioHandler.mediaItem.value!.duration ?? const Duration(seconds: 0))} kbps';
      });
    }
  }

  @override
  void initState() {
    _load();
    streamSubscription ??= audioHandler.mediaItem.listen((event) async {
      _load();
    });
    super.initState();
  }

  @override
  void dispose() {
    streamSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: value.isEmpty ? 0 : 1,
      duration: const Duration(milliseconds: 200),
      child: Material(
        color: context.colors.onSurface.withValues(alpha: .12),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: value.isEmpty
              ? null
              : () => openPage(context, const QualitySettings()),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              value.isEmpty ? 'MP3' : value,
              style: context.texts.labelMedium,
            ),
          ),
        ),
      ),
    );
  }
}

class LyricsIconButton extends StatelessWidget {
  final MediaItem item;
  const LyricsIconButton(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    final track = Track.fromMediaItem(item);
    final enabled = (track.lyrics?.id ?? '0') != '0';
    return IconButton(
      iconSize: 24,
      icon: Icon(ReFreezerIcons.lyrics_mic, semanticLabel: 'Lyrics'.i18n),
      onPressed: enabled
          ? () => openPage(context, LyricsScreen(trackId: track.id!))
          : null, // No action when disabled
    );
  }
}

class PlayerMenuButton extends StatelessWidget {
  final MediaItem item;
  const PlayerMenuButton(this.item, {super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 28,
      icon: Icon(Icons.more_horiz_rounded, semanticLabel: 'Options'.i18n),
      onPressed: () {
        MenuSheet m = MenuSheet(
          navigateCallback: () {
            Navigator.of(context).pop();
          },
        );
        final options = [m.sleepTimer(context), m.wakelock(context)];
        if (item.extras?['show'] == null) {
          m.defaultTrackMenu(
            Track.fromMediaItem(item),
            context: context,
            options: options,
          );
        } else {
          m.defaultShowEpisodeMenu(
            Show.fromJson(jsonDecode(item.extras?['show'])),
            ShowEpisode.fromMediaItem(item),
            context: context,
            options: options,
          );
        }
      },
    );
  }
}

class RepeatButton extends StatefulWidget {
  final double iconSize;
  const RepeatButton(this.iconSize, {super.key});

  @override
  _RepeatButtonState createState() => _RepeatButtonState();
}

class _RepeatButtonState extends State<RepeatButton> {
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (icon, label) = switch (GetIt.I<AudioPlayerHandler>().getLoopMode()) {
      LoopMode.off => (Icons.repeat_rounded, 'Repeat off'.i18n),
      LoopMode.all => (Icons.repeat_rounded, 'Repeat'.i18n),
      LoopMode.one => (Icons.repeat_one_rounded, 'Repeat one'.i18n),
    };
    final off = GetIt.I<AudioPlayerHandler>().getLoopMode() == LoopMode.off;
    return IconButton(
      iconSize: widget.iconSize,
      icon: Icon(
        icon,
        semanticLabel: label,
        color: off ? c.onSurface.withValues(alpha: .8) : c.primary,
      ),
      onPressed: () async {
        await GetIt.I<AudioPlayerHandler>().changeRepeat();
        if (mounted) setState(() {});
      },
    );
  }
}

/// Covers of the queue, swipe to change the track
class BigAlbumArt extends StatefulWidget {
  const BigAlbumArt({super.key});

  @override
  _BigAlbumArtState createState() => _BigAlbumArtState();
}

class _BigAlbumArtState extends State<BigAlbumArt> with WidgetsBindingObserver {
  final AudioPlayerHandler audioHandler = GetIt.I<AudioPlayerHandler>();
  late final PageController _pageController = PageController(
    initialPage: math.max(0, audioHandler.currentIndex),
  );
  late List<String> _covers = _coversOf(audioHandler.queue.value);
  late int _page = _pageController.initialPage;
  StreamSubscription? _currentItemAndQueueSub;
  bool _resumed = true;
  bool _changeTrackOnPageChange = true;

  @override
  void initState() {
    super.initState();
    _currentItemAndQueueSub =
        Rx.combineLatest2<MediaItem?, List<MediaItem>, void>(
          audioHandler.mediaItem,
          audioHandler.queue,
          (mediaItem, queue) {
            if (queue.isEmpty || !mounted) return;
            final covers = _coversOf(queue);
            if (!_same(covers, _covers)) setState(() => _covers = covers);
            _handleMediaItemChange(mediaItem);
          },
        ).listen((_) {});

    WidgetsBinding.instance.addObserver(this);
  }

  List<String> _coversOf(List<MediaItem> queue) => [
    for (final item in queue) item.artUri?.toString() ?? '',
  ];

  bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void _handleMediaItemChange(MediaItem? item) async {
    if (!_pageController.hasClients) return;
    final targetPage = audioHandler.queue.value.indexWhere(
      (i) => i.id == (item?.id ?? ''),
    );
    if (targetPage == -1) return;

    // No need to animating to the same page
    if (_pageController.page?.round() == targetPage) return;

    _changeTrackOnPageChange = false;
    final visible = _resumed && (ModalRoute.of(context)?.isCurrent ?? true);
    if (visible && (targetPage - _page).abs() == 1) {
      await _pageController.animateToPage(
        targetPage,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      // Not visible or far away, jump to the target page without animation
      _pageController.jumpToPage(targetPage);
    }
    _changeTrackOnPageChange = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _currentItemAndQueueSub?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final side = math.min(box.maxWidth - 48, box.maxHeight);
        return PageView.builder(
          controller: _pageController,
          //The shadow of the cover goes on outside
          clipBehavior: Clip.none,
          itemCount: _covers.length,
          onPageChanged: (int index) {
            setState(() => _page = index);
            // Only trigger if the page change is caused by user swiping
            if (_changeTrackOnPageChange) audioHandler.skipToQueueItem(index);
          },
          itemBuilder: (context, i) => Center(
            child: SizedBox.square(
              dimension: side,
              child: HeroMode(
                enabled: i == _page,
                child: Hero(
                  tag: playingCoverTag,
                  transitionOnUserGestures: true,
                  child: _art(context, _covers[i]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _art(BuildContext context, String url) {
    final radius = context.look.coverRadius;
    return Semantics(
      label: 'Album art'.i18n,
      image: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: rounded(radius),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(
                alpha: context.colors.brightness == Brightness.dark ? .42 : .22,
              ),
              blurRadius: 40,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: GestureDetector(
          onTap: url.isEmpty ? null : () => ImageViewer.open(context, url),
          child: Cover(url, radius: radius),
        ),
      ),
    );
  }
}

class SeekBar extends StatefulWidget {
  const SeekBar({super.key});

  @override
  _SeekBarState createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  final AudioPlayerHandler audioHandler = GetIt.I<AudioPlayerHandler>();
  // Don't focus on Slider - it doesn't work (and not needed)
  final FocusNode _focusNode = FocusNode(
    canRequestFocus: false,
    skipTraversal: true,
  );
  final Stream<void> _tick = Stream.periodic(const Duration(milliseconds: 250));
  bool _seeking = false;
  double _pos = 0;

  double get duration =>
      (audioHandler.mediaItem.value?.duration?.inMilliseconds ?? 1)
          .clamp(1, double.maxFinite)
          .toDouble();

  double get position {
    if (_seeking) return _pos.clamp(0, duration);
    return audioHandler.playbackState.value.position.inMilliseconds
        .toDouble()
        .clamp(0, duration);
  }

  //Duration to mm:ss
  String _timeString(double pos) {
    Duration d = Duration(milliseconds: pos.toInt());
    return "${d.inMinutes}:${d.inSeconds.remainder(60).toString().padLeft(2, '0')}";
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = context.texts.bodySmall!.copyWith(
      color: context.colors.onSurface.withValues(alpha: .78),
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return StreamBuilder(
      stream: _tick,
      builder: (BuildContext context, AsyncSnapshot snapshot) {
        return Stack(
          children: <Widget>[
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 8,
                trackGap: 4,
                thumbSize: WidgetStateProperty.resolveWith(
                  (s) => Size(4, s.contains(WidgetState.pressed) ? 26 : 18),
                ),
              ),
              child: Slider(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 15,
                ),
                focusNode: _focusNode,
                value: position,
                max: duration,
                semanticFormatterCallback: _timeString,
                onChangeStart: (double d) => setState(() {
                  _seeking = true;
                  _pos = d;
                }),
                onChanged: (double d) => setState(() => _pos = d),
                onChangeEnd: (double d) async {
                  await audioHandler.seek(Duration(milliseconds: d.round()));
                  if (!mounted) return;
                  setState(() {
                    _pos = d;
                    _seeking = false;
                  });
                },
              ),
            ),
            //In the space that the finger gets around the bar
            Positioned(
              left: 24,
              right: 24,
              bottom: 0,
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(_timeString(position), style: time),
                      Text(_timeString(duration), style: time),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      CoverTheme.playing(child: const _Queue());
}

class _Queue extends StatefulWidget {
  const _Queue();

  @override
  _QueueState createState() => _QueueState();
}

class _QueueState extends State<_Queue> {
  AudioPlayerHandler audioHandler = GetIt.I<AudioPlayerHandler>();
  late StreamSubscription _queueStateSub;
  final ScrollController _scrollController = ScrollController();
  int? _previousMediaItemIndex;

  @override
  void initState() {
    super.initState();
    _queueStateSub = audioHandler.queueStateStream.listen((queueState) {
      if (mounted) setState(() {});
      if (queueState.queueIndex != _previousMediaItemIndex) {
        //Start at the playing track, then follow it
        final jump = _previousMediaItemIndex == null;
        _previousMediaItemIndex = queueState.queueIndex;
        _scrollToCurrentItem(jump: jump);
      }
    });
  }

  @override
  void dispose() {
    _queueStateSub.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  //Every row has the same height, so the place of a track is known
  double get _extent =>
      math.max(68, MediaQuery.textScalerOf(context).scale(62));

  void _scrollToCurrentItem({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final offset =
          math.max(0, (audioHandler.queueState.queueIndex ?? 0) - 1) * _extent;
      final target = math.min(
        offset,
        _scrollController.position.maxScrollExtent,
      );
      if (jump) {
        _scrollController.jumpTo(target);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  Widget _tile(int index, {required Key key, bool handle = false}) {
    final mediaItem = audioHandler.queueState.queue[index];
    return TrackTile(
      Track.fromMediaItem(mediaItem),
      key: key,
      onTap: () async {
        await audioHandler.skipToQueueItem(index);
        if (mounted) Navigator.of(context).pop();
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            iconSize: 20,
            icon: Icon(Icons.close_rounded, semanticLabel: 'Remove'.i18n),
            onPressed: () => audioHandler.removeQueueItem(mediaItem),
          ),
          if (handle)
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 12, 10, 12),
                child: Icon(
                  Icons.drag_handle_rounded,
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final queueState = audioHandler.queueState;
    final shuffled = queueState.shuffleMode == AudioServiceShuffleMode.all;
    final padding = EdgeInsets.only(bottom: BottomGap.of(context));

    return Scaffold(
      appBar: FreezerAppBar(
        'Queue'.i18n,
        actions: <Widget>[
          IconButton(
            isSelected: shuffled,
            style: shuffled
                ? IconButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: context.colors.onPrimary,
                  )
                : null,
            icon: Icon(Icons.shuffle_rounded, semanticLabel: 'Shuffle'.i18n),
            onPressed: audioHandler.toggleShuffle,
          ),
          IconButton(
            icon: Icon(
              Icons.delete_sweep_rounded,
              semanticLabel: 'Clear all'.i18n,
            ),
            onPressed: () async {
              await audioHandler.clearQueue();
              mainNavigatorKey.currentState!.popUntil((route) => route.isFirst);
            },
          ),
        ],
      ),
      body: SideSafe(
        child: queueState.queue.isEmpty
            ? EmptyState(Icons.queue_music_rounded, 'Queue is empty'.i18n)
            : shuffled // No manual re-ordring in shuffle mode
            ? ListView.builder(
                controller: _scrollController,
                padding: padding,
                itemExtent: _extent,
                itemCount: queueState.queue.length,
                itemBuilder: (context, index) => _tile(
                  index,
                  key: Key('${queueState.queue[index].id}_$index'),
                ),
              )
            : ReorderableListView.builder(
                scrollController: _scrollController,
                padding: padding,
                itemExtent: _extent,
                itemCount: queueState.queue.length,
                buildDefaultDragHandles: false,
                proxyDecorator: (child, index, animation) => Material(
                  color: context.colors.surfaceContainerHighest,
                  shape: rounded(context.look.cardRadius),
                  child: child,
                ),
                onReorderItem: (int oldIndex, int newIndex) async {
                  if (oldIndex == newIndex) return;
                  await audioHandler.moveQueueItem(oldIndex, newIndex);
                },
                itemBuilder: (context, index) =>
                    ReorderableDelayedDragStartListener(
                      key: Key('${queueState.queue[index].id}_$index'),
                      index: index,
                      child: _tile(
                        index,
                        key: ValueKey(queueState.queue[index].id),
                        handle: true,
                      ),
                    ),
              ),
      ),
    );
  }
}

//Open artist page of the now playing track (from the artist text in player)
void openNowPlayingArtist(BuildContext context) {
  MediaItem? mi = GetIt.I<AudioPlayerHandler>().mediaItem.value;
  if (mi == null || mi.extras?['show'] != null) return;
  List<Artist> artists = (Track.fromMediaItem(mi).artists ?? [])
      .where((a) => (a.id ?? '').isNotEmpty && a.id != 'null')
      .toList();
  if (artists.isEmpty) return;

  pickArtist(context, artists, (a) {
    //Close player, artist page is pushed to the navigator below it
    Navigator.of(context).pop();
    customNavigatorKey.currentState?.push(
      MaterialPageRoute(builder: (context) => ArtistDetails(a)),
    );
  });
}
