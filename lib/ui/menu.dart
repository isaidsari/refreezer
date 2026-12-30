import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get_it/get_it.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../api/cache.dart';
import '../api/deezer.dart';
import '../api/definitions.dart';
import '../api/download.dart';
import '../utils/navigator_keys.dart';
import '../service/audio_service.dart';
import '../translations.i18n.dart';
import '../ui/details_screens.dart';
import '../ui/error.dart';
import 'theme/cover_theme.dart';
import 'theme/look.dart';
import 'widgets/buttons.dart';
import 'widgets/cover.dart';
import 'widgets/page.dart';
import 'widgets/scrolling_text.dart';
import 'widgets/states.dart';
import 'widgets/wheel_picker.dart';

class MenuSheet {
  Function navigateCallback;

  // Use no-op callback if not provided
  MenuSheet({Function? navigateCallback})
    : navigateCallback = navigateCallback ?? (() {});

  //===================
  // DEFAULT
  //===================

  /// The sheet that is open, there is only one at a time
  static ModalRoute? _sheet;

  void show(
    BuildContext context,
    List<Widget> options, {
    Widget? header,
    String? cover,
  }) {
    //Over the mini player and the tabs, so on the outer navigator
    showModalBottomSheet(
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 640),
      context: context,
      builder: (BuildContext context) {
        _sheet = ModalRoute.of(context);
        return CoverTheme(
          url: cover,
          child: _Sheet(header: header, options: options),
        );
      },
    );
  }

  //===================
  // TRACK
  //===================

  void showWithTrack(BuildContext context, Track track, List<Widget> options) {
    show(
      context,
      options,
      cover: track.albumArt?.thumb,
      header: _SheetHeader(
        cover: track.albumArt?.thumb,
        title: track.title ?? '',
        subtitle: track.artistString,
        details: [track.album?.title, track.durationString],
      ),
    );
  }

  //Default track options
  void defaultTrackMenu(
    Track track, {
    required BuildContext context,
    List<Widget> options = const [],
    Function? onRemove,
  }) {
    showWithTrack(context, track, [
      addToQueueNext(track, context),
      addToQueue(track, context),
      (cache.checkTrackFavorite(track))
          ? removeFavoriteTrack(track, context, onUpdate: onRemove)
          : addTrackFavorite(track, context),
      addToPlaylist(track, context),
      downloadTrack(track, context),
      offlineTrack(track, context),
      shareTile('track', track.id ?? ''),
      playMix(track, context),
      showAlbum(track.album!, context),
      ...List.generate(
        track.artists?.length ?? 0,
        (i) => showArtist(track.artists![i], context),
      ),
      ...options,
    ]);
  }

  //===================
  // TRACK OPTIONS
  //===================

  Widget addToQueueNext(Track t, BuildContext context) => ListTile(
    title: Text('Play next'.i18n),
    leading: const Icon(Icons.queue_play_next_rounded),
    onTap: () async {
      //-1 = next
      await GetIt.I<AudioPlayerHandler>().insertQueueItem(-1, t.toMediaItem());
      close();
    },
  );

  Widget addToQueue(Track t, BuildContext context) => ListTile(
    title: Text('Add to queue'.i18n),
    leading: const Icon(Icons.queue_music_rounded),
    onTap: () async {
      await GetIt.I<AudioPlayerHandler>().addQueueItem(t.toMediaItem());
      close();
    },
  );

  Widget addTrackFavorite(Track t, BuildContext context) => ListTile(
    title: Text('Add track to favorites'.i18n),
    leading: const Icon(Icons.favorite_border_rounded),
    onTap: () async {
      await deezerAPI.addFavoriteTrack(t.id!);
      //Make track offline, if favorites are offline
      Playlist p = Playlist(id: deezerAPI.favoritesPlaylistId);
      if (await downloadManager.checkOffline(playlist: p)) {
        downloadManager.addOfflinePlaylist(p);
      }
      Fluttertoast.showToast(
        msg: 'Added to library'.i18n,
        gravity: ToastGravity.BOTTOM,
        toastLength: Toast.LENGTH_SHORT,
      );
      //Add to cache
      cache.libraryTracks ??= [];
      cache.libraryTracks?.add(t.id!);

      close();
    },
  );

  Widget downloadTrack(Track t, BuildContext context) => ListTile(
    title: Text('Download'.i18n),
    leading: const Icon(Icons.download_rounded),
    onTap: () async {
      if (await downloadManager.addOfflineTrack(
            t,
            private: false,
            isSingleton: true,
          ) !=
          false) {
        showDownloadStartedToast();
      }
      close();
    },
  );

  Widget addToPlaylist(Track t, BuildContext context) => ListTile(
    title: Text('Add to playlist'.i18n),
    leading: const Icon(Icons.playlist_add_rounded),
    onTap: () async {
      //Show dialog to pick playlist
      await showDialog(
        context: context,
        builder: (context) {
          return SelectPlaylistDialog(
            track: t,
            callback: (Playlist p) async {
              await deezerAPI.addToPlaylist(t.id!, p.id!);
              //Update the playlist if offline
              if (await downloadManager.checkOffline(playlist: p)) {
                downloadManager.addOfflinePlaylist(p);
              }
              Fluttertoast.showToast(
                msg: 'Track added to'.i18n + ' ${p.title}',
                toastLength: Toast.LENGTH_SHORT,
                gravity: ToastGravity.BOTTOM,
              );
            },
          );
        },
      );
      close();
    },
  );

  Widget removeFromPlaylist(Track t, Playlist p, BuildContext context) =>
      ListTile(
        title: Text('Remove from playlist'.i18n),
        leading: const Icon(Icons.delete_outline_rounded),
        onTap: () async {
          await deezerAPI.removeFromPlaylist(t.id!, p.id!);
          Fluttertoast.showToast(
            msg: 'Track removed from'.i18n + ' ${p.title}',
            toastLength: Toast.LENGTH_SHORT,
            gravity: ToastGravity.BOTTOM,
          );
          close();
        },
      );

  Widget removeFavoriteTrack(
    Track t,
    BuildContext context, {
    Function? onUpdate,
  }) => ListTile(
    title: Text('Remove favorite'.i18n),
    leading: const Icon(Icons.heart_broken_rounded),
    onTap: () async {
      await deezerAPI.removeFavorite(t.id!);
      //Check if favorites playlist is offline, update it
      Playlist p = Playlist(id: deezerAPI.favoritesPlaylistId);
      if (await downloadManager.checkOffline(playlist: p)) {
        await downloadManager.addOfflinePlaylist(p);
      }
      //Remove from cache
      cache.libraryTracks?.removeWhere((i) => i == t.id);
      Fluttertoast.showToast(
        msg: 'Track removed from library'.i18n,
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
      );
      if (onUpdate != null) onUpdate();
      close();
    },
  );

  //Redirect to artist page (ie from track)
  Widget showArtist(Artist a, BuildContext context) => ListTile(
    title: Text(
      'Go to'.i18n + ' ${a.name}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    leading: const Icon(Icons.person_rounded),
    onTap: () {
      close();
      customNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => ArtistDetails(a)),
      );

      navigateCallback();
    },
  );

  Widget showAlbum(Album a, BuildContext context) => ListTile(
    title: Text(
      'Go to'.i18n + ' ${a.title}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    leading: const Icon(Icons.album_rounded),
    onTap: () {
      close();
      customNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => AlbumDetails(a)),
      );

      navigateCallback();
    },
  );

  Widget playMix(Track track, BuildContext context) => ListTile(
    title: Text('Play mix'.i18n),
    leading: const Icon(Icons.sensors_rounded),
    onTap: () async {
      GetIt.I<AudioPlayerHandler>().playMix(track.id!, track.title!);
      close();
    },
  );

  Widget offlineTrack(Track track, BuildContext context) => FutureBuilder(
    future: downloadManager.checkOffline(track: track),
    builder: (innerContext, snapshot) {
      bool isOffline = snapshot.data ?? (track.offline ?? false);
      return ListTile(
        title: Text(isOffline ? 'Remove offline'.i18n : 'Offline'.i18n),
        leading: const Icon(Icons.offline_pin_rounded),
        onTap: () async {
          if (isOffline) {
            await downloadManager.removeOfflineTracks([track]);
            Fluttertoast.showToast(
              msg: 'Track removed from offline!'.i18n,
              gravity: ToastGravity.BOTTOM,
              toastLength: Toast.LENGTH_SHORT,
            );
          } else {
            await downloadManager.addOfflineTrack(track, private: true);
          }
          close();
        },
      );
    },
  );

  //===================
  // ALBUM
  //===================

  //Default album options
  void defaultAlbumMenu(
    Album album, {
    required BuildContext context,
    List<Widget> options = const [],
    Function? onRemove,
  }) {
    show(
      context,
      [
        (album.library != null && onRemove != null)
            ? removeAlbum(album, context, onRemove: onRemove)
            : libraryAlbum(album, context),
        downloadAlbum(album, context),
        offlineAlbum(album, context),
        shareTile('album', album.id!),
        ...options,
      ],
      cover: album.art?.thumb,
      header: _SheetHeader(
        cover: album.art?.thumb,
        title: album.title ?? '',
        subtitle: album.artistString,
        details: [
          if ((album.releaseDate ?? '').length >= 4)
            album.releaseDate!.substring(0, 4),
        ],
      ),
    );
  }

  //===================
  // ALBUM OPTIONS
  //===================

  Widget downloadAlbum(Album a, BuildContext context) => ListTile(
    title: Text('Download'.i18n),
    leading: const Icon(Icons.download_rounded),
    onTap: () async {
      close();
      if (await downloadManager.addOfflineAlbum(a, private: false) != false) {
        showDownloadStartedToast();
      }
    },
  );

  Widget offlineAlbum(Album a, BuildContext context) => ListTile(
    title: Text('Make offline'.i18n),
    leading: const Icon(Icons.offline_pin_rounded),
    onTap: () async {
      await deezerAPI.addFavoriteAlbum(a.id!);
      await downloadManager.addOfflineAlbum(a, private: true);
      close();
      showDownloadStartedToast();
    },
  );

  Widget libraryAlbum(Album a, BuildContext context) => ListTile(
    title: Text('Add to library'.i18n),
    leading: const Icon(Icons.library_add_rounded),
    onTap: () async {
      await deezerAPI.addFavoriteAlbum(a.id!);
      Fluttertoast.showToast(
        msg: 'Added to library'.i18n,
        gravity: ToastGravity.BOTTOM,
      );
      close();
    },
  );

  //Remove album from favorites
  Widget removeAlbum(
    Album a,
    BuildContext context, {
    required Function onRemove,
  }) => ListTile(
    title: Text('Remove album'.i18n),
    leading: const Icon(Icons.delete_outline_rounded),
    onTap: () async {
      await deezerAPI.removeAlbum(a.id!);
      await downloadManager.removeOfflineAlbum(a.id!);
      Fluttertoast.showToast(
        msg: 'Album removed'.i18n,
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
      );
      onRemove();
      close();
    },
  );

  //===================
  // ARTIST
  //===================

  void defaultArtistMenu(
    Artist artist, {
    required BuildContext context,
    List<Widget> options = const [],
    Function? onRemove,
  }) {
    show(
      context,
      [
        (artist.library != null)
            ? removeArtist(artist, context, onRemove: onRemove)
            : favoriteArtist(artist, context),
        shareTile('artist', artist.id!),
        ...options,
      ],
      cover: artist.picture?.thumb,
      header: _SheetHeader(
        cover: artist.picture?.thumb,
        circular: true,
        title: artist.name ?? '',
      ),
    );
  }

  //===================
  // ARTIST OPTIONS
  //===================

  Widget removeArtist(Artist a, BuildContext context, {Function? onRemove}) =>
      ListTile(
        title: Text('Remove from favorites'.i18n),
        leading: const Icon(Icons.heart_broken_rounded),
        onTap: () async {
          await deezerAPI.removeArtist(a.id!);
          Fluttertoast.showToast(
            msg: 'Artist removed from library'.i18n,
            toastLength: Toast.LENGTH_SHORT,
            gravity: ToastGravity.BOTTOM,
          );
          if (onRemove != null) onRemove();
          close();
        },
      );

  Widget favoriteArtist(Artist a, BuildContext context) => ListTile(
    title: Text('Add to favorites'.i18n),
    leading: const Icon(Icons.favorite_border_rounded),
    onTap: () async {
      await deezerAPI.addFavoriteArtist(a.id!);
      Fluttertoast.showToast(
        msg: 'Added to library'.i18n,
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
      );
      close();
    },
  );

  //===================
  // PLAYLIST
  //===================

  void defaultPlaylistMenu(
    Playlist playlist, {
    required BuildContext context,
    List<Widget> options = const [],
    Function? onRemove,
    Function? onUpdate,
  }) {
    show(
      context,
      [
        (playlist.library != null)
            ? removePlaylistLibrary(playlist, context, onRemove: onRemove)
            : addPlaylistLibrary(playlist, context),
        addPlaylistOffline(playlist, context),
        downloadPlaylist(playlist, context),
        shareTile('playlist', playlist.id!),
        if (playlist.user?.id == deezerAPI.userId)
          editPlaylist(playlist, context: context, onUpdate: onUpdate),
        ...options,
      ],
      cover: playlist.image?.thumb,
      header: _SheetHeader(
        cover: playlist.image?.thumb,
        title: playlist.title ?? '',
        subtitle: playlist.user?.name,
        details: [
          if ((playlist.trackCount ?? 0) > 0) tracksCount(playlist.trackCount!),
        ],
      ),
    );
  }

  //===================
  // PLAYLIST OPTIONS
  //===================

  Widget removePlaylistLibrary(
    Playlist p,
    BuildContext context, {
    Function? onRemove,
  }) => ListTile(
    title: Text('Remove from library'.i18n),
    leading: const Icon(Icons.delete_outline_rounded),
    onTap: () async {
      if (p.user?.id?.trim() == deezerAPI.userId) {
        //Delete playlist if own
        await deezerAPI.deletePlaylist(p.id!);
      } else {
        //Just remove from library
        await deezerAPI.removePlaylist(p.id!);
      }
      downloadManager.removeOfflinePlaylist(p.id!);
      if (onRemove != null) onRemove();
      close();
    },
  );

  Widget addPlaylistLibrary(Playlist p, BuildContext context) => ListTile(
    title: Text('Add playlist to library'.i18n),
    leading: const Icon(Icons.favorite_border_rounded),
    onTap: () async {
      await deezerAPI.addPlaylist(p.id!);
      Fluttertoast.showToast(
        msg: 'Added playlist to library'.i18n,
        gravity: ToastGravity.BOTTOM,
      );
      close();
    },
  );

  Widget addPlaylistOffline(Playlist p, BuildContext context) => ListTile(
    title: Text('Make playlist offline'.i18n),
    leading: const Icon(Icons.offline_pin_rounded),
    onTap: () async {
      //Add to library
      await deezerAPI.addPlaylist(p.id!);
      downloadManager.addOfflinePlaylist(p, private: true);
      close();
      showDownloadStartedToast();
    },
  );

  Widget downloadPlaylist(Playlist p, BuildContext context) => ListTile(
    title: Text('Download playlist'.i18n),
    leading: const Icon(Icons.download_rounded),
    onTap: () async {
      close();
      if (await downloadManager.addOfflinePlaylist(p, private: false) !=
          false) {
        showDownloadStartedToast();
      }
    },
  );

  Widget editPlaylist(
    Playlist p, {
    required BuildContext context,
    Function? onUpdate,
  }) => ListTile(
    title: Text('Edit playlist'.i18n),
    leading: const Icon(Icons.edit_rounded),
    onTap: () async {
      await showDialog(
        context: context,
        builder: (context) => CreatePlaylistDialog(playlist: p),
      );
      close();
      if (onUpdate != null) onUpdate();
    },
  );

  //===================
  // SHOW/EPISODE
  //===================

  void defaultShowEpisodeMenu(
    Show s,
    ShowEpisode e, {
    required BuildContext context,
    List<Widget> options = const [],
  }) {
    show(
      context,
      [
        shareTile('episode', e.id!),
        shareShow(s.id!),
        downloadExternalEpisode(e),
        ...options,
      ],
      cover: s.art?.thumb,
      header: _SheetHeader(
        cover: s.art?.thumb,
        title: e.title ?? '',
        subtitle: s.name,
        details: [if (e.duration != null) e.durationString],
      ),
    );
  }

  Widget shareShow(String id) => ListTile(
    title: Text('Share show'.i18n),
    leading: const Icon(Icons.share_rounded),
    onTap: () async {
      SharePlus.instance.share(
        ShareParams(text: 'https://deezer.com/show/$id'),
      );
    },
  );

  //Open direct download link in browser
  Widget downloadExternalEpisode(ShowEpisode e) => ListTile(
    title: Text('Download externally'.i18n),
    leading: const Icon(Icons.download_rounded),
    onTap: () async {
      if (e.url != null) await launchUrlString(e.url!);
    },
  );

  //===================
  // OTHER
  //===================

  void showDownloadStartedToast() {
    Fluttertoast.showToast(
      msg: 'Downloads added!'.i18n,
      gravity: ToastGravity.BOTTOM,
      toastLength: Toast.LENGTH_SHORT,
    );
  }

  //Create playlist
  Future createPlaylist(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return const CreatePlaylistDialog();
      },
    );
  }

  Widget shareTile(String type, String id) => ListTile(
    title: Text('Share'.i18n),
    leading: const Icon(Icons.share_rounded),
    onTap: () async {
      SharePlus.instance.share(
        ShareParams(text: 'https://deezer.com/$type/$id'),
      );
    },
  );

  Widget sleepTimer(BuildContext context) => ListTile(
    title: Text('Sleep timer'.i18n),
    leading: const Icon(Icons.bedtime_rounded),
    onTap: () async {
      showDialog(
        context: context,
        builder: (context) {
          return const SleepTimerDialog();
        },
      );
    },
  );

  Widget wakelock(BuildContext context) => ListTile(
    title: Text(
      cache.wakelock
          ? 'Allow screen to turn off'.i18n
          : 'Keep the screen on'.i18n,
    ),
    leading: const Icon(Icons.lightbulb_outline_rounded),
    onTap: () async {
      close();
      //Enable
      if (!cache.wakelock) {
        WakelockPlus.enable();
        Fluttertoast.showToast(
          msg: 'Wakelock enabled!'.i18n,
          gravity: ToastGravity.BOTTOM,
        );
        cache.wakelock = true;
        return;
      }
      //Disable
      WakelockPlus.disable();
      Fluttertoast.showToast(
        msg: 'Wakelock disabled!'.i18n,
        gravity: ToastGravity.BOTTOM,
      );
      cache.wakelock = false;
    },
  );

  ///Close the sheet, if it is still there
  static void close() {
    final sheet = _sheet;
    _sheet = null;
    if (sheet == null || !sheet.isActive) return;
    if (sheet.isCurrent) {
      sheet.navigator?.pop();
    } else {
      sheet.navigator?.removeRoute(sheet);
    }
  }
}

/// Cover, title and what it is, at the top of a menu
class _SheetHeader extends StatelessWidget {
  final String? cover;
  final bool circular;
  final String title;
  final String? subtitle;
  final List<String?> details;
  const _SheetHeader({
    required this.cover,
    required this.title,
    this.subtitle,
    this.circular = false,
    this.details = const [],
  });

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;
    final last = details.where((d) => (d ?? '').isNotEmpty).join(' · ');
    return Padding(
      padding: EdgeInsets.fromLTRB(
        context.look.margin,
        2,
        context.look.margin,
        14,
      ),
      child: Row(
        children: [
          Cover(
            cover,
            size: 72,
            radius: context.look.cardRadius,
            circular: circular,
            label: 'Album art'.i18n,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ScrollingText(title, style: context.texts.titleLarge),
                if ((subtitle ?? '').isNotEmpty)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodyMedium!.copyWith(color: muted),
                  ),
                if (last.isNotEmpty)
                  Text(
                    last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall!.copyWith(color: muted),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  final Widget? header;
  final List<Widget> options;
  const _Sheet({required this.header, required this.options});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = MediaQuery.sizeOf(context);
    return Material(
      color: c.surfaceContainerLow,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(context.look.sheetRadius),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: size.height * (size.width > size.height ? .92 : .78),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: c.onSurface.withValues(alpha: .3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            ?header,
            if (header != null) const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  top: 6,
                  bottom: MediaQuery.paddingOf(context).bottom + 12,
                ),
                child: ListTileTheme.merge(
                  minTileHeight: 52,
                  titleTextStyle: context.texts.bodyLarge!.copyWith(
                    fontSize: 15,
                  ),
                  child: Column(children: options),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SleepTimerDialog extends StatefulWidget {
  const SleepTimerDialog({super.key});

  @override
  _SleepTimerDialogState createState() => _SleepTimerDialogState();
}

class _SleepTimerDialogState extends State<SleepTimerDialog> {
  int hours = 0;
  int minutes = 30;

  String _endTime() {
    return '${cache.sleepTimerTime!.hour.toString().padLeft(2, '0')}:${cache.sleepTimerTime!.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Sleep timer'.i18n),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Text('Hours:'.i18n),
                  WheelPicker(
                    value: hours,
                    min: 0,
                    max: 69,
                    onChanged: (v) => setState(() => hours = v),
                  ),
                ],
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Text('Minutes:'.i18n),
                  WheelPicker(
                    value: minutes,
                    min: 0,
                    max: 60,
                    onChanged: (v) => setState(() => minutes = v),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (cache.sleepTimerTime != null)
            Text(
              'Current timer ends at'.i18n + ': ' + _endTime(),
              textAlign: TextAlign.center,
            ),
        ],
      ),
      actions: [
        TextButton(
          child: Text('Dismiss'.i18n),
          onPressed: () {
            Navigator.of(context).pop();
          },
        ),
        if (cache.sleepTimer != null)
          TextButton(
            child: Text('Cancel current timer'.i18n),
            onPressed: () {
              cache.sleepTimer!.cancel();
              cache.sleepTimer = null;
              cache.sleepTimerTime = null;
              Navigator.of(context).pop();
            },
          ),
        FilledButton(
          child: Text('Save'.i18n),
          onPressed: () {
            Duration duration = Duration(hours: hours, minutes: minutes);
            cache.sleepTimer?.cancel();
            //Create timer
            cache.sleepTimer = Stream.fromFuture(Future.delayed(duration))
                .listen((_) {
                  GetIt.I<AudioPlayerHandler>().pause();
                  cache.sleepTimer?.cancel();
                  cache.sleepTimerTime = null;
                  cache.sleepTimer = null;
                });
            cache.sleepTimerTime = DateTime.now().add(duration);
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

class SelectPlaylistDialog extends StatefulWidget {
  final Track? track;
  final Function callback;
  const SelectPlaylistDialog({this.track, required this.callback, super.key});

  @override
  _SelectPlaylistDialogState createState() => _SelectPlaylistDialogState();
}

class _SelectPlaylistDialogState extends State<SelectPlaylistDialog> {
  bool createNew = false;
  late final Future<List<Playlist>> _playlists = deezerAPI.getPlaylists();

  @override
  Widget build(BuildContext context) {
    //Create new playlist
    if (createNew) {
      if (widget.track == null) {
        return const CreatePlaylistDialog();
      }
      return CreatePlaylistDialog(tracks: [widget.track!]);
    }

    return AlertDialog(
      title: Text('Select playlist'.i18n),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 16),
      content: SizedBox(
        width: 400,
        child: FutureBuilder(
          future: _playlists,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const SizedBox(height: 180, child: ErrorScreen());
            }
            if (snapshot.connectionState != ConnectionState.done) {
              return const SizedBox(height: 120, child: Loading());
            }

            final playlists = snapshot.data!;
            return ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: Text('Create new playlist'.i18n),
                  leading: Container(
                    width: 48,
                    height: 48,
                    decoration: ShapeDecoration(
                      color: context.colors.secondaryContainer,
                      shape: rounded(context.look.tileRadius),
                    ),
                    child: Icon(
                      Icons.add_rounded,
                      color: context.colors.primary,
                    ),
                  ),
                  onTap: () => setState(() => createNew = true),
                ),
                for (final playlist in playlists)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(
                      playlist.title ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    leading: Cover(playlist.image?.thumb, size: 48),
                    onTap: () {
                      widget.callback(playlist);
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class CreatePlaylistDialog extends StatefulWidget {
  final List<Track>? tracks;
  //If playlist not null, update
  final Playlist? playlist;
  const CreatePlaylistDialog({this.tracks, this.playlist, super.key});

  @override
  _CreatePlaylistDialogState createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends State<CreatePlaylistDialog> {
  int _playlistType = 1;
  String _title = '';
  String _description = '';
  late final TextEditingController _titleController;
  late final TextEditingController _descController;

  //Create or edit mode
  bool get edit => widget.playlist != null;

  @override
  void initState() {
    //Edit playlist mode
    if (edit) {
      _title = widget.playlist?.title ?? '';
      _description = widget.playlist?.description ?? '';
    }

    _titleController = TextEditingController(text: _title);
    _descController = TextEditingController(text: _description);

    super.initState();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(edit ? 'Edit playlist'.i18n : 'Create playlist'.i18n),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            decoration: InputDecoration(labelText: 'Title'.i18n),
            controller: _titleController,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (String s) => _title = s,
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (String s) => _description = s,
            controller: _descController,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: 'Description'.i18n),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              for (final (type, name) in [
                (1, 'Private'.i18n),
                (2, 'Collaborative'.i18n),
              ])
                PickChip(
                  name,
                  selected: _playlistType == type,
                  onSelected: (_) => setState(() => _playlistType = type),
                ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          child: Text('Cancel'.i18n),
          onPressed: () => Navigator.of(context).pop(),
        ),
        FilledButton(
          child: Text(edit ? 'Update'.i18n : 'Create'.i18n),
          onPressed: () async {
            if (edit) {
              //Update
              await deezerAPI.updatePlaylist(
                widget.playlist!.id!,
                _titleController.value.text,
                _descController.value.text,
                status: _playlistType,
              );
              Fluttertoast.showToast(
                msg: 'Playlist updated!'.i18n,
                gravity: ToastGravity.BOTTOM,
              );
            } else {
              List<String> tracks = [];
              tracks = widget.tracks?.map<String>((t) => t.id!).toList() ?? [];
              await deezerAPI.createPlaylist(
                _title,
                status: _playlistType,
                description: _description,
                trackIds: tracks,
              );
              Fluttertoast.showToast(
                msg: 'Playlist created!'.i18n,
                gravity: ToastGravity.BOTTOM,
              );
            }
            if (context.mounted) Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
