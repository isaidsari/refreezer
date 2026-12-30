import 'package:material_ui/material_ui.dart';
import 'package:cached_network_image/cached_network_image.dart';

import '../api/definitions.dart';
import 'theme/cover_palette.dart';

ImagesDatabase imagesDatabase = ImagesDatabase();

/// Colors of the covers seen so far
class ImagesDatabase {
  final Map<String, Future<CoverPalette>> _palettes = {};
  final Map<String, CoverPalette> _known = {};

  CoverPalette? knownPalette(String url) => _known[url];

  Future<CoverPalette> getPalette(String url) {
    return _palettes.putIfAbsent(url, () async {
      try {
        return _known[url] = await CoverPalette.fromProvider(
          coverProvider(url),
        );
      } catch (_) {
        _palettes.remove(url);
        rethrow;
      }
    });
  }
}

ImageProvider coverProvider(String url) =>
    (url.startsWith('http') ? CachedNetworkImageProvider(url) : AssetImage(url))
        as ImageProvider;

/// Picture from the network (kept on the device) or from the assets
class CachedImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;

  const CachedImage({super.key, required this.url, this.width, this.height});

  @override
  Widget build(BuildContext context) {
    final empty = NoCover(width: width, height: height);
    if (url.isEmpty) return empty;
    if (!url.startsWith('http')) {
      return Image.asset(url, width: width, height: height, fit: BoxFit.cover);
    }

    //Decode at displayed size instead of full image size (less memory and decoding while scrolling)
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return CachedNetworkImage(
      imageUrl: url,
      width: width,
      height: height,
      fit: BoxFit.cover,
      memCacheWidth: (width != null && width!.isFinite)
          ? (width! * dpr).round()
          : null,
      fadeInDuration: const Duration(milliseconds: 200),
      placeholder: (context, url) => empty,
      errorWidget: (context, url, error) => empty,
    );
  }
}

/// In place of a cover that is loading or missing
class NoCover extends StatelessWidget {
  final double? width;
  final double? height;
  final IconData icon;
  const NoCover({
    super.key,
    this.width,
    this.height,
    this.icon = Icons.music_note_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      color: c.surfaceContainerHighest,
      child: LayoutBuilder(
        builder: (context, box) => Icon(
          icon,
          size:
              (box.biggest.shortestSide.isFinite
                  ? box.biggest.shortestSide
                  : 48) *
              .4,
          color: c.onSurfaceVariant.withValues(alpha: .6),
        ),
      ),
    );
  }
}

extension CoverSizes on ImageDetails {
  /// Sharp enough for a card. Offline items only know the address they were
  /// saved with
  String? get card => imageHash != null && type != null
      ? customUrl('400', '400')
      : (full ?? thumb);
}
