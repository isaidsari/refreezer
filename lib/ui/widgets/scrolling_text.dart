import 'package:material_ui/material_ui.dart';

/// One line of text that slides back and forth when it doesn't fit.
class ScrollingText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  const ScrollingText(
    this.text, {
    super.key,
    this.style,
    this.textAlign = TextAlign.start,
  });

  @override
  State<ScrollingText> createState() => _ScrollingTextState();
}

class _ScrollingTextState extends State<ScrollingText> {
  final ScrollController _controller = ScrollController();
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(ScrollingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      if (_controller.hasClients) _controller.jumpTo(0);
      _restart();
    }
  }

  void _restart() =>
      WidgetsBinding.instance.addPostFrameCallback((_) => _scroll(++_run));

  Future<void> _scroll(int run) async {
    bool active() => mounted && run == _run && _controller.hasClients;

    while (active()) {
      final double extent = _controller.position.maxScrollExtent;
      if (!mounted || extent <= 0 || MediaQuery.disableAnimationsOf(context)) {
        return;
      }
      final duration = Duration(milliseconds: 600 + (extent * 28).round());
      for (final target in [extent, 0.0]) {
        await Future.delayed(const Duration(seconds: 2));
        if (!active()) return;
        await _controller.animateTo(
          target,
          duration: duration,
          curve: Curves.easeInOut,
        );
      }
    }
  }

  @override
  void dispose() {
    _run++;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          controller: _controller,
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              textAlign: widget.textAlign,
              style: widget.style,
            ),
          ),
        ),
      ),
    );
  }
}
