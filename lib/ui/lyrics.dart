import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/rendering.dart';
import 'package:get_it/get_it.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../api/deezer.dart';
import '../api/definitions.dart';
import '../service/audio_service.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../ui/error.dart';
import 'player_bar.dart';
import 'player_screen.dart';
import 'theme/cover_theme.dart';
import 'theme/look.dart';
import 'widgets/cover.dart';
import 'widgets/states.dart';

class LyricsScreen extends StatefulWidget {
  final Lyrics? lyrics;
  final String trackId;

  const LyricsScreen({this.lyrics, required this.trackId, super.key});

  @override
  _LyricsScreenState createState() => _LyricsScreenState();
}

class _LyricsScreenState extends State<LyricsScreen> {
  String appBarTitle = 'Lyrics'.i18n;
  Lyrics? lyrics;
  bool _loading = true;
  bool _error = false;
  int _currentIndex = -1;
  Timer? _timer;
  final ScrollController _controller = ScrollController();
  StreamSubscription? _mediaItemSub;
  //To find the place of a line, they have different heights
  List<GlobalKey> _lineKeys = [];
  //The reader scrolled, don't pull the page away
  DateTime _touched = DateTime(0);

  @override
  void initState() {
    super.initState();
    _load();

    //Enable visualizer
    if (settings.lyricsVisualizer) {
      GetIt.I<AudioPlayerHandler>().startVisualizer();
    }

    //Track change = exit lyrics
    _mediaItemSub = GetIt.I<AudioPlayerHandler>().mediaItem.listen((event) {
      if (event?.id != widget.trackId && mounted) Navigator.of(context).pop();
    });
  }

  Future _load() async {
    if (widget.lyrics?.isLoaded() == true) {
      _updateLyricsState(widget.lyrics!);
      return;
    }

    try {
      Lyrics l = await deezerAPI.lyrics(widget.trackId);
      _updateLyricsState(l);
    } catch (e) {
      _timer?.cancel();
      if (!mounted) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  void _updateLyricsState(Lyrics lyrics) {
    if (!mounted) return;
    String screenTitle = 'Lyrics'.i18n;

    if (lyrics.isSynced()) {
      _startSyncTimer();
    } else if ((lyrics.isUnsynced())) {
      screenTitle = 'Unsynchronized lyrics'.i18n;
      _timer?.cancel();
    }

    if (lyrics.errorMessage != null) {
      Logger.root.warning(
        'Error loading lyrics for track id ${widget.trackId}: ${lyrics.errorMessage}',
      );
    }

    setState(() {
      appBarTitle = screenTitle;
      this.lyrics = lyrics;
      _lineKeys = [
        for (int i = 0; i < (lyrics.syncedLyrics?.length ?? 0); i++)
          GlobalKey(),
      ];
      _loading = false;
      _error = false;
    });
  }

  void _startSyncTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  //Update current lyric index
  void _sync() {
    if (_loading || !mounted) return;
    final position = GetIt.I<AudioPlayerHandler>().playbackState.value.position;
    final index = lyrics!.syncedLyrics!.lastIndexWhere(
      (l) => (l.offset ?? Duration.zero) <= position,
    );
    if (index == _currentIndex) return;
    setState(() => _currentIndex = index);
    if (DateTime.now().difference(_touched) > const Duration(seconds: 3)) {
      _scrollTo(index);
    }
  }

  //Put the line a bit above the middle of the page
  void _scrollTo(int index) {
    if (index < 0 || !_controller.hasClients) return;
    final line = _lineKeys[index].currentContext?.findRenderObject();
    if (line == null) return;
    final viewport = RenderAbstractViewport.of(line);
    final position = _controller.position;
    final target = viewport
        .getOffsetToReveal(line, .38)
        .offset
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _mediaItemSub?.cancel();
    _controller.dispose();
    //Stop visualizer
    if (settings.lyricsVisualizer) {
      GetIt.I<AudioPlayerHandler>().stopVisualizer();
    }
    super.dispose();
  }

  Widget _synced(BuildContext context) {
    final c = context.colors;
    final style = context.texts.headlineSmall!.copyWith(
      fontSize: 26,
      height: 1.25,
      letterSpacing: -.3,
    );
    final lines = lyrics!.syncedLyrics!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < lines.length; i++)
          InkWell(
            key: _lineKeys[i],
            borderRadius: BorderRadius.circular(12),
            onTap: lines[i].offset == null
                ? null
                : () {
                    _touched = DateTime(0);
                    GetIt.I<AudioPlayerHandler>().seek(lines[i].offset!);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                style: style.copyWith(
                  color: i == _currentIndex
                      ? c.onSurface
                      : c.onSurface.withValues(
                          alpha: i < _currentIndex ? .38 : .5,
                        ),
                ),
                child: Text(
                  (lines[i].text ?? '').isEmpty ? '♪' : lines[i].text!,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _visualizer(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: StreamBuilder(
      stream: GetIt.I<AudioPlayerHandler>().visualizerStream,
      builder: (BuildContext context, AsyncSnapshot snapshot) {
        List<double> data = snapshot.data ?? [];
        if (data.isEmpty) return const SizedBox.shrink();
        double width = MediaQuery.of(context).size.width / data.length - 0.25;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            data.length,
            (i) => AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              color: context.colors.primary,
              height: data[i] * 100,
              width: width,
            ),
          ),
        );
      },
    ),
  );

  Widget _body(BuildContext context) {
    //Shouldn't really happen, empty lyrics have own text
    if (_error) return const ErrorScreen();
    if (_loading) return const Loading();

    final synced = lyrics?.syncedLyrics?.isNotEmpty ?? false;
    final Widget text = synced
        ? _synced(context)
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SelectableText(
              lyrics?.unsyncedLyrics ?? '',
              style: context.texts.titleLarge!.copyWith(height: 1.55),
            ),
          );
    final half = MediaQuery.sizeOf(context).height * .3;
    return NotificationListener<UserScrollNotification>(
      onNotification: (n) {
        if (n.direction != ScrollDirection.idle) _touched = DateTime.now();
        return false;
      },
      //Lines come out of the dark at both ends
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black,
            Colors.black,
            Colors.transparent,
          ],
          stops: [0, .06, .88, 1],
        ).createShader(r),
        child: SingleChildScrollView(
          controller: _controller,
          padding: EdgeInsets.fromLTRB(16, 24, 16, synced ? half : 48),
          child: SizedBox(width: double.infinity, child: text),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CoverTheme.playing(
    child: Builder(
      builder: (context) => Scaffold(
        body: Stack(
          children: [
            const Positioned.fill(child: PlayerBackground()),
            if (settings.lyricsVisualizer) _visualizer(context),
            SafeArea(
              child: Column(
                children: [
                  _bar(context),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        bottom: settings.lyricsVisualizer ? 100 : 0,
                      ),
                      child: _body(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _bar(BuildContext context) => StreamBuilder<MediaItem?>(
    stream: GetIt.I<AudioPlayerHandler>().mediaItem,
    initialData: GetIt.I<AudioPlayerHandler>().mediaItem.value,
    builder: (context, snapshot) {
      final item = snapshot.data;
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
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
            const SizedBox(width: 4),
            Cover(PlayingCover.urlOf(item), size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item?.displayTitle ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleMedium,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    appBarTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall!.copyWith(
                      color: context.colors.onSurface.withValues(alpha: .75),
                    ),
                  ),
                ],
              ),
            ),
            const PlayPauseButton(28),
          ],
        ),
      );
    },
  );
}
