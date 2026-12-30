import 'package:audio_service/audio_service.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../service/audio_service.dart';
import '../translations.i18n.dart';
import 'player_screen.dart';
import 'theme/cover_theme.dart';
import 'theme/look.dart';
import 'widgets/cover.dart';

/// Tag of the cover that grows from the mini player into the player
const Object playingCoverTag = 'playing-cover';

void openPlayer(BuildContext context) =>
    Navigator.of(context).push(PlayerRoute());

/// Mini player over the navigation bar
class PlayerBar extends StatefulWidget {
  const PlayerBar({super.key});

  @override
  _PlayerBarState createState() => _PlayerBarState();
}

class _PlayerBarState extends State<PlayerBar> {
  final AudioPlayerHandler audioHandler = GetIt.I<AudioPlayerHandler>();
  final FocusNode _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: audioHandler.mediaItem,
      initialData: audioHandler.mediaItem.value,
      builder: (context, snapshot) {
        final item = snapshot.data;
        return AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: item == null
              ? const SizedBox(width: double.infinity)
              : _bar(context, item),
        );
      },
    );
  }

  Widget _bar(BuildContext context, MediaItem item) {
    final c = context.colors;
    final on = c.onPrimaryContainer;
    return GestureDetector(
      onHorizontalDragEnd: (DragEndDetails details) async {
        if ((details.primaryVelocity ?? 0) < -100) {
          // Swiped left
          await audioHandler.skipToPrevious();
        } else if ((details.primaryVelocity ?? 0) > 100) {
          // Swiped right
          await audioHandler.skipToNext();
        }
      },
      onVerticalDragEnd: (DragEndDetails details) {
        // Swiped up
        if ((details.primaryVelocity ?? 0) < -100) openPlayer(context);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
        child: ListenableBuilder(
          listenable: _focusNode,
          builder: (context, child) => Material(
            color: c.primaryContainer,
            // For Android TV: show where the focus is
            shape: RoundedSuperellipseBorder(
              side: _focusNode.hasPrimaryFocus
                  ? BorderSide(color: c.primary, width: 3)
                  : BorderSide.none,
              borderRadius: BorderRadius.circular(18),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
          child: InkWell(
            focusNode: _focusNode,
            onTap: () => openPlayer(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
              child: Row(
                children: [
                  Hero(
                    tag: playingCoverTag,
                    transitionOnUserGestures: true,
                    child: Cover(
                      PlayingCover.urlOf(item),
                      size: 48,
                      radius: 11,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.displayTitle ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.titleSmall!.copyWith(
                            color: on,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.displaySubtitle ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.bodySmall!.copyWith(
                            color: on.withValues(alpha: .78),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconTheme.merge(
                    data: IconThemeData(color: on),
                    child: IconButtonTheme(
                      data: IconButtonThemeData(
                        style: IconButton.styleFrom(
                          foregroundColor: on,
                          disabledForegroundColor: on.withValues(alpha: .35),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (MediaQuery.sizeOf(context).width >= 480)
                            const PrevNextButton(
                              28,
                              prev: true,
                              hidePrev: true,
                            ),
                          const _ProgressRing(child: PlayPauseButton(24)),
                          const PrevNextButton(28),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How far the track is, around the play button
class _ProgressRing extends StatelessWidget {
  final Widget child;
  const _ProgressRing({required this.child});

  double get _progress {
    final handler = GetIt.I<AudioPlayerHandler>();
    final duration = handler.mediaItem.value?.duration?.inMilliseconds ?? 0;
    if (duration == 0 ||
        handler.playbackState.value.processingState ==
            AudioProcessingState.idle) {
      return 0;
    }
    return (handler.playbackState.value.position.inMilliseconds / duration)
        .clamp(0, 1)
        .toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox.square(
      dimension: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ExcludeSemantics(
            child: StreamBuilder(
              stream: Stream.periodic(const Duration(milliseconds: 500)),
              builder: (context, _) => SizedBox.square(
                dimension: 42,
                child: CircularProgressIndicator(
                  value: _progress,
                  strokeWidth: 3,
                  strokeCap: StrokeCap.round,
                  backgroundColor: c.onPrimaryContainer.withValues(alpha: .16),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class PrevNextButton extends StatelessWidget {
  final double size;
  final bool prev;
  final bool hidePrev;

  const PrevNextButton(
    this.size, {
    super.key,
    this.prev = false,
    this.hidePrev = false,
  });

  @override
  Widget build(BuildContext context) {
    final handler = GetIt.I<AudioPlayerHandler>();
    return StreamBuilder(
      stream: handler.queueStateStream,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final enabled = (prev ? state?.hasPrevious : state?.hasNext) ?? false;
        if (prev && !enabled && hidePrev) return const SizedBox.shrink();
        return IconButton(
          icon: Icon(
            prev ? Icons.skip_previous_rounded : Icons.skip_next_rounded,
            semanticLabel: prev ? 'Play previous'.i18n : 'Play next'.i18n,
          ),
          iconSize: size,
          onPressed: !enabled
              ? null
              : prev
              ? handler.skipToPrevious
              : handler.skipToNext,
        );
      },
    );
  }
}

/// Play or pause, spins while the track loads
class PlayPauseButton extends StatefulWidget {
  final double size;

  /// Filled circle around it
  final Color? background;
  final double? circle;
  const PlayPauseButton(this.size, {super.key, this.background, this.circle});

  @override
  _PlayPauseButtonState createState() => _PlayPauseButtonState();
}

class _PlayPauseButtonState extends State<PlayPauseButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  late final Animation<double> _animation = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final handler = GetIt.I<AudioPlayerHandler>();
    return StreamBuilder(
      stream: handler.playbackState,
      builder: (context, snapshot) {
        final playbackState = handler.playbackState.value;
        final playing = playbackState.playing;
        final processingState = playbackState.processingState;
        final loading =
            !playing &&
            (processingState == AudioProcessingState.buffering ||
                processingState == AudioProcessingState.loading);
        final available =
            playing ||
            processingState == AudioProcessingState.ready ||
            processingState == AudioProcessingState.idle;

        // Animated icon by pato05
        // Morph from pause to play or from play to pause
        if (playing) {
          _controller.forward();
        } else {
          _controller.reverse();
        }

        final Widget icon;
        if (loading) {
          icon = SizedBox.square(
            dimension: widget.size * .8,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: IconTheme.of(context).color,
            ),
          );
        } else {
          icon = AnimatedIcon(
            icon: AnimatedIcons.play_pause,
            progress: _animation,
            size: widget.size,
            semanticLabel: playing ? 'Pause'.i18n : 'Play'.i18n,
          );
        }
        final onPressed = available
            ? (playing ? handler.pause : handler.play)
            : null;

        if (widget.background == null) {
          return IconButton(
            icon: icon,
            color: IconTheme.of(context).color,
            iconSize: widget.size,
            onPressed: onPressed,
          );
        }
        return Material(
          color: widget.background,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            focusColor: IconTheme.of(context).color?.withValues(alpha: .3),
            child: SizedBox.square(
              dimension: widget.circle,
              child: Center(child: icon),
            ),
          ),
        );
      },
    );
  }
}
