import 'package:material_ui/material_ui.dart';

import '../cached_image.dart';
import '../theme/look.dart';

/// Square (or round) cover with the corners of the look
class Cover extends StatelessWidget {
  final String? url;
  final double? size;
  final double? radius;
  final bool circular;
  final String? label;

  const Cover(
    this.url, {
    super.key,
    this.size,
    this.radius,
    this.circular = false,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final image = AspectRatio(
      aspectRatio: 1,
      child: (url ?? '').isEmpty
          ? NoCover(
              icon: circular ? Icons.person_rounded : Icons.music_note_rounded,
            )
          : CachedImage(url: url!, width: size, height: size),
    );
    final clipped = circular
        ? ClipOval(child: image)
        : ClipRSuperellipse(
            borderRadius: BorderRadius.circular(
              radius ?? context.look.tileRadius,
            ),
            child: image,
          );
    return Semantics(
      label: label,
      image: true,
      excludeSemantics: label == null,
      child: SizedBox(width: size, height: size, child: clipped),
    );
  }
}

/// Bars that jump while the track plays
class PlayingBars extends StatefulWidget {
  final Color? color;
  final double height;
  final bool playing;
  const PlayingBars({
    super.key,
    this.color,
    this.height = 14,
    this.playing = true,
  });

  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars>
    with SingleTickerProviderStateMixin {
  static const _low = [.35, .9, .3, .6];
  static const _high = [.8, .4, 1.0, .35];
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(PlayingBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) _run();
  }

  void _run() {
    if (widget.playing && !MediaQuery.disableAnimationsOf(context)) {
      _controller.repeat(reverse: true);
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? context.colors.primary;
    return RepaintBoundary(
      child: SizedBox(
        width: 18,
        height: widget.height,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (int i = 0; i < 4; i++)
                Container(
                  width: 3,
                  height:
                      widget.height *
                      (_low[i] +
                          (_high[i] - _low[i]) *
                              Curves.easeInOut.transform(_controller.value)),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(1.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
