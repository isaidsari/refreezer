import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// Full screen picture with pinch and double tap zoom.
/// Tapping it, pinching it small or dragging it away closes it.
class ImageViewer extends StatefulWidget {
  final String url;
  const ImageViewer(this.url, {super.key});

  static Future<void> open(BuildContext context, String url) =>
      Navigator.of(context, rootNavigator: true).push(
        PageRouteBuilder(
          opaque: false,
          barrierColor: Colors.black87,
          pageBuilder: (context, a, b) => ImageViewer(url),
          transitionsBuilder: (context, a, b, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  final TransformationController _transform = TransformationController();
  Offset _doubleTap = Offset.zero;
  bool _zoomed = false;

  double get _scale => _transform.value.getMaxScaleOnAxis();

  @override
  void initState() {
    super.initState();
    _transform.addListener(() {
      final zoomed = _scale > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_zoomed) {
      _transform.value = Matrix4.identity();
      return;
    }
    const scale = 3.0;
    _transform.value = Matrix4.identity()
      ..translateByDouble(
        -_doubleTap.dx * (scale - 1),
        -_doubleTap.dy * (scale - 1),
        0,
        1,
      )
      ..scaleByDouble(scale, scale, scale, 1);
  }

  @override
  Widget build(BuildContext context) {
    final viewer = GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      onDoubleTapDown: (d) => _doubleTap = d.localPosition,
      onDoubleTap: _toggleZoom,
      child: InteractiveViewer(
        transformationController: _transform,
        minScale: 0.5,
        maxScale: 8,
        onInteractionEnd: (d) {
          if (_scale < 0.75) Navigator.of(context).maybePop();
        },
        child: SizedBox.expand(
          child: CachedNetworkImage(
            imageUrl: widget.url,
            fit: BoxFit.contain,
            errorWidget: (context, url, error) =>
                Image.asset('assets/cover.jpg'),
          ),
        ),
      ),
    );
    return Dismissible(
      key: const Key('image_viewer'),
      direction: _zoomed ? DismissDirection.none : DismissDirection.vertical,
      onDismissed: (_) => Navigator.of(context).pop(),
      child: viewer,
    );
  }
}
