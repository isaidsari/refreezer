import 'package:material_ui/material_ui.dart';

import '../theme/look.dart';

/// Spinner in the middle of the space it gets
class Loading extends StatelessWidget {
  final double padding;

  /// Only as high as the spinner, in a dialog
  final bool compact;
  const Loading({super.key, this.padding = 24, this.compact = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(padding),
    child: Center(
      heightFactor: compact ? 1 : null,
      child: const CircularProgressIndicator(),
    ),
  );
}

/// Nothing to show
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String text;
  const EmptyState(this.icon, this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: c.primary),
            ),
            const SizedBox(height: 18),
            Text(
              text,
              textAlign: TextAlign.center,
              style: context.texts.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

/// Grey shape in place of something that is loading, fades in and out
class Bone extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  const Bone({super.key, this.width, required this.height, this.radius = 6});

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: ShapeDecoration(
      color: context.colors.onSurface.withValues(alpha: .09),
      shape: rounded(radius),
    ),
  );
}

class Bones extends StatefulWidget {
  final Widget child;
  const Bones({super.key, required this.child});

  /// Rows of a list
  factory Bones.tiles({int count = 6, bool numbers = false}) => Bones(
    child: Column(
      children: [
        for (int i = 0; i < count; i++) _BoneTile(i, numbers: numbers),
      ],
    ),
  );

  @override
  State<Bones> createState() => _BonesState();
}

class _BonesState extends State<Bones> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FadeTransition(
      opacity: Tween(
        begin: .45,
        end: 1.0,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: widget.child,
    ),
  );
}

class _BoneTile extends StatelessWidget {
  final int index;
  final bool numbers;
  const _BoneTile(this.index, {required this.numbers});

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: look.margin, vertical: 8),
      child: Row(
        children: [
          if (numbers)
            const Bone(width: 18, height: 16)
          else
            Bone(
              width: look.tileCover,
              height: look.tileCover,
              radius: look.tileRadius,
            ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Bone(width: 120.0 + (index * 47) % 90, height: 15),
                const SizedBox(height: 8),
                Bone(width: 80.0 + (index * 31) % 50, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
