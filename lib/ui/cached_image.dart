import 'package:material_ui/material_ui.dart';
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import '../translations.i18n.dart';
import 'theme/cover_palette.dart';
import 'widgets/image_viewer.dart';

ImagesDatabase imagesDatabase = ImagesDatabase();

class ImagesDatabase {
  /*
  !!! Using the wrappers so i don't have to rewrite most of the code, because of migration to cached network image
  */

  void saveImage(String url) {
    CachedNetworkImageProvider(url);
  }

  final Map<String, Future<CoverPalette>> _palettes = {};

  Future<CoverPalette> getPalette(String url) {
    return _palettes.putIfAbsent(url, () async {
      try {
        return await CoverPalette.fromProvider(CachedNetworkImageProvider(url));
      } catch (_) {
        _palettes.remove(url);
        rethrow;
      }
    });
  }

  Future<Color> getPrimaryColor(String url) async {
    CoverPalette palette = await getPalette(url);
    return palette.accent ?? palette.dominant;
  }
}

class CachedImage extends StatefulWidget {
  final String url;
  final double? width;
  final double? height;
  final bool circular;
  final bool fullThumb;
  final bool rounded;

  const CachedImage(
      {super.key,
      required this.url,
      this.height,
      this.width,
      this.circular = false,
      this.fullThumb = false,
      this.rounded = false});

  @override
  _CachedImageState createState() => _CachedImageState();
}

class _CachedImageState extends State<CachedImage> {
  @override
  Widget build(BuildContext context) {
    if (widget.rounded) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8.0),
        child: CachedImage(
            url: widget.url,
            height: widget.height,
            width: widget.width,
            circular: false,
            rounded: false,
            fullThumb: widget.fullThumb),
      );
    }

    if (widget.circular) {
      return ClipOval(
          child: CachedImage(
        url: widget.url,
        height: widget.height,
        width: widget.width,
        circular: false,
        rounded: false,
        fullThumb: widget.fullThumb,
      ));
    }

    if (!widget.url.startsWith('http')) {
      return Image.asset(
        widget.url,
        width: widget.width,
        height: widget.height,
      );
    }

    //Decode at displayed size instead of full image size (less memory and decoding while scrolling)
    double dpr = MediaQuery.devicePixelRatioOf(context);
    return CachedNetworkImage(
      imageUrl: widget.url,
      width: widget.width,
      height: widget.height,
      memCacheWidth: (widget.width != null && widget.width!.isFinite) ? (widget.width! * dpr).round() : null,
      placeholder: (context, url) {
        if (widget.fullThumb) {
          return Image.asset(
            'assets/cover.jpg',
            width: widget.width,
            height: widget.height,
          );
        }
        return Image.asset('assets/cover_thumb.jpg', width: widget.width, height: widget.height);
      },
      errorWidget: (context, url, error) =>
          Image.asset('assets/cover_thumb.jpg', width: widget.width, height: widget.height),
    );
  }
}

class ZoomableImage extends StatelessWidget {
  final String url;
  final bool rounded;
  final double? width;

  const ZoomableImage({super.key, required this.url, this.rounded = false, this.width});

  @override
  Widget build(BuildContext context) {
    return TextButton(
        child: Semantics(
          label: 'Album art'.i18n,
          child: CachedImage(
            url: url,
            rounded: rounded,
            width: width,
            fullThumb: true,
          ),
        ),
        onPressed: () => ImageViewer.open(context, url));
  }
}
