import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';

import '../api/deezer.dart';
import '../api/definitions.dart';
import '../api/download.dart';
import '../service/audio_service.dart';
import '../translations.i18n.dart';
import 'cached_image.dart';
import 'theme/look.dart';
import 'widgets/cover.dart';
import 'widgets/page.dart';

//===================
// ROWS OF A LIST
//===================

class TrackTile extends StatefulWidget {
  final Track track;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget? trailing;

  /// Shown in place of the cover, for lists where every cover is the same
  final int? number;

  /// Leave out the artist when it's the one on top of the page
  final bool showArtist;

  const TrackTile(
    this.track, {
    this.onTap,
    this.onHold,
    this.trailing,
    this.number,
    this.showArtist = true,
    super.key,
  });

  @override
  _TrackTileState createState() => _TrackTileState();
}

class _TrackTileState extends State<TrackTile> {
  StreamSubscription? _mediaItemSub;
  bool _isOffline = false;
  bool nowPlaying = false;

  @override
  void initState() {
    //Listen to media item changes, update text color if currently playing
    _mediaItemSub = GetIt.I<AudioPlayerHandler>().mediaItem.listen((item) {
      final playing = widget.track.id == item?.id;
      if (mounted && playing != nowPlaying) {
        setState(() => nowPlaying = playing);
      }
    });
    _checkOffline();
    super.initState();
  }

  void _checkOffline() {
    final track = widget.track;
    downloadManager.checkOffline(track: track).then((b) {
      if (mounted && track.id == widget.track.id && b != _isOffline) {
        setState(() => _isOffline = b);
      }
    });
  }

  @override
  void didUpdateWidget(TrackTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    //Sorting puts another track in the same place
    if (oldWidget.track.id == widget.track.id) return;
    nowPlaying =
        widget.track.id == GetIt.I<AudioPlayerHandler>().mediaItem.value?.id;
    _isOffline = false;
    _checkOffline();
  }

  @override
  void dispose() {
    _mediaItemSub?.cancel();
    super.dispose();
  }

  Widget _bars(Color color) => StreamBuilder(
    stream: GetIt.I<AudioPlayerHandler>().playbackState,
    builder: (context, snapshot) =>
        PlayingBars(color: color, playing: snapshot.data?.playing ?? false),
  );

  Widget _leading(BuildContext context) {
    final look = context.look;
    final c = context.colors;
    if (widget.number != null) {
      return SizedBox(
        width: 26,
        child: nowPlaying
            ? Align(alignment: Alignment.centerLeft, child: _bars(c.primary))
            : Text(
                '${widget.number}',
                maxLines: 1,
                style: context.texts.bodyMedium!.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
      );
    }
    final cover = Cover(widget.track.albumArt?.thumb, size: look.tileCover);
    if (!nowPlaying) return cover;
    return Stack(
      alignment: Alignment.center,
      children: [
        cover,
        ClipRSuperellipse(
          borderRadius: BorderRadius.circular(look.tileRadius),
          child: ColoredBox(
            color: Colors.black.withValues(alpha: .5),
            child: SizedBox.square(dimension: look.tileCover),
          ),
        ),
        _bars(Colors.white),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final Track track = widget.track;
    final c = context.colors;
    final small = context.texts.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final artist = track.artistString ?? '';

    final tile = ListTile(
      minTileHeight: widget.number == null ? 68 : 56,
      selected: nowPlaying,
      title: Text(
        track.title ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: nowPlaying ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ),
      subtitle: widget.showArtist && artist.isNotEmpty
          ? Text(
              artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: small,
            )
          : null,
      leading: _leading(context),
      onTap: widget.onTap,
      onLongPress: widget.onHold,
      contentPadding: EdgeInsets.only(
        left: context.look.margin,
        right: widget.trailing == null ? context.look.margin : 8,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (track.explicit ?? false) const ExplicitBadge(),
          if (_isOffline)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(
                Icons.offline_pin_rounded,
                color: c.primary,
                size: 17,
                semanticLabel: 'Offline'.i18n,
              ),
            ),
          if (track.isUnavailable)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(
                Icons.block_rounded,
                size: 17,
                color: c.onSurfaceVariant,
                semanticLabel: 'Unavailable'.i18n,
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(track.durationString ?? '', style: small),
          ),
          if (widget.trailing != null) widget.trailing!,
        ],
      ),
    );
    //Track not provided by Deezer, can't be played or downloaded
    if (track.isUnavailable) return Opacity(opacity: 0.45, child: tile);
    return tile;
  }
}

class ExplicitBadge extends StatelessWidget {
  const ExplicitBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 16,
      height: 16,
      margin: const EdgeInsets.only(left: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.onSurfaceVariant.withValues(alpha: .28),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        'E',
        textScaler: TextScaler.noScaling,
        style: context.texts.labelSmall!.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: c.onSurface,
        ),
      ),
    );
  }
}

/// What every row with a cover, a title and a line below has in common
class CoverTile extends StatelessWidget {
  final String? cover;
  final bool circular;
  final String title;
  final String? subtitle;
  final List<Widget> badges;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget? trailing;

  const CoverTile({
    super.key,
    required this.cover,
    required this.title,
    this.subtitle,
    this.circular = false,
    this.badges = const [],
    this.onTap,
    this.onHold,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 72,
    leading: Cover(cover, size: context.look.tileCover + 4, circular: circular),
    title: Row(
      children: [
        Flexible(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        ...badges,
      ],
    ),
    subtitle: (subtitle ?? '').isEmpty
        ? null
        : Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: onTap,
    onLongPress: onHold,
    contentPadding: EdgeInsets.only(
      left: context.look.margin,
      right: trailing == null ? context.look.margin : 8,
    ),
    trailing: trailing,
  );
}

String _albumLine(Album album) => [
  if ((album.artistString ?? '').isNotEmpty) album.artistString!,
  //Release year, helps telling apart re-releases (e.g. deluxe editions) with similar titles
  if ((album.releaseDate ?? '').length >= 4) album.releaseDate!.substring(0, 4),
].join(' · ');

class AlbumTile extends StatelessWidget {
  final Album album;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget? trailing;

  const AlbumTile(
    this.album, {
    super.key,
    this.onTap,
    this.onHold,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => CoverTile(
    cover: album.art?.thumb,
    title: album.title ?? '',
    subtitle: _albumLine(album),
    badges: [
      if (album.isExplicit) const ExplicitBadge(),
      if (album.isClean)
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Text(
            'Clean'.i18n,
            style: context.texts.labelSmall!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
    ],
    onTap: onTap,
    onHold: onHold,
    trailing: trailing,
  );
}

String _playlistLine(Playlist playlist) {
  if (playlist.user?.name == '' || playlist.user?.id == deezerAPI.userId) {
    if (playlist.trackCount == null) return '';
    return tracksCount(playlist.trackCount!);
  }
  return playlist.user?.name ?? '';
}

class PlaylistTile extends StatelessWidget {
  final Playlist playlist;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget? trailing;

  const PlaylistTile(
    this.playlist, {
    super.key,
    this.onHold,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => CoverTile(
    cover: playlist.image?.thumb,
    title: playlist.title ?? '',
    subtitle: _playlistLine(playlist),
    onTap: onTap,
    onHold: onHold,
    trailing: trailing,
  );
}

class ArtistHorizontalTile extends StatelessWidget {
  final Artist artist;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget? trailing;

  const ArtistHorizontalTile(
    this.artist, {
    super.key,
    this.onHold,
    this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => CoverTile(
    cover: artist.picture?.thumb,
    circular: true,
    title: artist.name ?? '',
    onTap: onTap,
    onHold: onHold,
    trailing: trailing,
  );
}

class ShowTile extends StatelessWidget {
  final Show show;
  final VoidCallback? onTap;
  final VoidCallback? onHold;

  const ShowTile(this.show, {super.key, this.onTap, this.onHold});

  @override
  Widget build(BuildContext context) => CoverTile(
    cover: show.art?.thumb,
    title: show.name ?? '',
    subtitle: show.description,
    onTap: onTap,
    onHold: onHold,
  );
}

class ShowEpisodeTile extends StatelessWidget {
  final ShowEpisode episode;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget? trailing;

  const ShowEpisodeTile(
    this.episode, {
    super.key,
    this.onTap,
    this.onHold,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;
    final margin = context.look.margin;
    return InkWell(
      onLongPress: onHold,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          margin,
          12,
          trailing == null ? margin : 4,
          12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${episode.publishedDate} · ${episode.durationString}',
                    style: context.texts.labelSmall!.copyWith(color: muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    episode.title ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleMedium,
                  ),
                  if ((episode.description ?? '').isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      episode.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.bodySmall!.copyWith(color: muted),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

//===================
// CARDS
//===================

/// Cover with a title and a line under it
class CoverCard extends StatelessWidget {
  final String? cover;
  final String title;
  final String? subtitle;
  final int subtitleLines;
  final bool circular;
  final Widget? overlay;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onHold;

  const CoverCard({
    super.key,
    required this.cover,
    required this.title,
    this.subtitle,
    this.subtitleLines = 1,
    this.circular = false,
    this.overlay,
    this.width,
    this.onTap,
    this.onHold,
  });

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final size = width ?? look.cardWidth;
    final align = circular ? TextAlign.center : TextAlign.start;
    return SizedBox(
      width: size,
      child: InkWell(
        onTap: onTap,
        onLongPress: onHold,
        borderRadius: BorderRadius.circular(look.cardRadius),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Cover(
                  cover,
                  size: size,
                  radius: look.cardRadius,
                  circular: circular,
                ),
                if (overlay != null) Positioned.fill(child: overlay!),
              ],
            ),
            const SizedBox(height: 9),
            if (title.isNotEmpty)
              Text(
                title,
                maxLines: 1,
                textAlign: align,
                overflow: TextOverflow.ellipsis,
                style: context.texts.titleSmall,
              ),
            if ((subtitle ?? '').isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                maxLines: subtitleLines,
                textAlign: align,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodySmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}

class AlbumCard extends StatelessWidget {
  final Album album;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  const AlbumCard(this.album, {super.key, this.width, this.onTap, this.onHold});

  @override
  Widget build(BuildContext context) => CoverCard(
    cover: album.art?.card,
    title: album.title ?? '',
    subtitle: _albumLine(album),
    width: width,
    onTap: onTap,
    onHold: onHold,
  );
}

class ArtistTile extends StatelessWidget {
  final Artist artist;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  const ArtistTile(
    this.artist, {
    super.key,
    this.width,
    this.onTap,
    this.onHold,
  });

  @override
  Widget build(BuildContext context) => CoverCard(
    cover: artist.picture?.card,
    circular: true,
    title: artist.name ?? '',
    width: width ?? context.look.cardWidth - 24,
    onTap: onTap,
    onHold: onHold,
  );
}

class PlaylistCardTile extends StatelessWidget {
  final Playlist playlist;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  const PlaylistCardTile(
    this.playlist, {
    super.key,
    this.width,
    this.onTap,
    this.onHold,
  });

  @override
  Widget build(BuildContext context) => CoverCard(
    cover: playlist.image?.card,
    title: playlist.title ?? '',
    subtitle: _playlistLine(playlist),
    width: width,
    onTap: onTap,
    onHold: onHold,
  );
}

class ShowCard extends StatelessWidget {
  final Show show;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  const ShowCard(this.show, {super.key, this.width, this.onTap, this.onHold});

  @override
  Widget build(BuildContext context) => CoverCard(
    cover: show.art?.card,
    title: show.name ?? '',
    width: width,
    onTap: onTap,
    onHold: onHold,
  );
}

class SmartTrackListTile extends StatelessWidget {
  final SmartTrackList smartTrackList;
  final double? width;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  const SmartTrackListTile(
    this.smartTrackList, {
    super.key,
    this.width,
    this.onHold,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = context.look.cardRadius;
    return CoverCard(
      cover: smartTrackList.cover?.card,
      title: '',
      subtitle: smartTrackList.subtitle,
      subtitleLines: 3,
      width: width,
      onTap: onTap,
      onHold: onHold,
      overlay: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: .55),
                Colors.black.withValues(alpha: 0),
              ],
              stops: const [0, .7],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              smartTrackList.title ?? '',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.texts.titleMedium!.copyWith(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Coloured surface made of a blurred picture, so that any picture works as
/// the background of a text
class BlurredTile extends StatelessWidget {
  final String? image;
  final Color? color;
  final double radius;
  final double dim;
  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final Widget child;

  const BlurredTile({
    super.key,
    this.image,
    this.color,
    required this.radius,
    this.dim = .28,
    this.onTap,
    this.onHold,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? context.colors.primaryContainer,
      shape: rounded(radius),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if ((image ?? '').isNotEmpty) ...[
            RepaintBoundary(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(
                  sigmaX: 14,
                  sigmaY: 14,
                  tileMode: TileMode.clamp,
                ),
                child: Transform.scale(
                  scale: 1.2,
                  child: CachedImage(url: image!),
                ),
              ),
            ),
            ColoredBox(color: Colors.black.withValues(alpha: dim)),
          ],
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap, onLongPress: onHold, child: child),
          ),
        ],
      ),
    );
  }
}

class ChannelTile extends StatelessWidget {
  final DeezerChannel channel;
  final double? width;
  final VoidCallback? onTap;
  const ChannelTile(this.channel, {super.key, this.width, this.onTap});

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final w = width ?? look.cardWidth + 20;
    final hasImage = channel.backgroundImage != null;
    final Color background =
        channel.backgroundColor ?? context.colors.surfaceContainerHighest;
    // Deezer website seems to always use white for title over logo image
    final Color textColor = !hasImage && background.computeLuminance() > .5
        ? Colors.black
        : Colors.white;
    return SizedBox(
      width: w,
      height: w * .52,
      child: Material(
        color: background,
        shape: rounded(look.cardRadius),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasImage)
              CachedImage(
                url:
                    channel.backgroundImage?.customUrl(
                      '134',
                      '264',
                      quality: '100',
                    ) ??
                    '',
              ),
            if (channel.logoImage != null)
              CachedImage(url: channel.logoImage?.thumbUrl ?? ''),
            if (channel.title != null && channel.logo == null)
              Align(
                alignment: Alignment.bottomLeft,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    channel.title!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleMedium!.copyWith(
                      color: textColor,
                    ),
                  ),
                ),
              ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(onTap: onTap),
            ),
          ],
        ),
      ),
    );
  }
}
