import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get_it/get_it.dart';
import 'package:logging/logging.dart';

import '../api/cache.dart';
import '../api/deezer.dart';
import '../api/definitions.dart';
import '../api/download.dart';
import '../api/importer.dart';
import '../service/audio_service.dart';
import '../settings.dart';
import '../translations.i18n.dart';
import '../ui/details_screens.dart';
import '../ui/downloads_screen.dart';
import '../ui/elements.dart';
import '../ui/error.dart';
import '../ui/importer_screen.dart';
import '../ui/tiles.dart';
import 'menu.dart';
import 'theme/look.dart';
import 'widgets/buttons.dart';
import 'widgets/cover_page.dart';
import 'widgets/group.dart';
import 'widgets/page.dart';
import 'widgets/sorting.dart';
import 'widgets/states.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _shuffling = false;

  Future _shuffle() async {
    if (_shuffling) return;
    setState(() => _shuffling = true);
    try {
      List<Track> tracks = await deezerAPI.libraryShuffle();
      if (tracks.isNotEmpty) {
        GetIt.I<AudioPlayerHandler>().playFromTrackList(
          tracks,
          tracks[0].id!,
          QueueSource(
            id: 'libraryshuffle',
            source: 'libraryshuffle',
            text: 'Library shuffle'.i18n,
          ),
        );
      }
    } catch (e, st) {
      Logger.root.severe('Error loading library shuffle', e, st);
    }
    if (mounted) setState(() => _shuffling = false);
  }

  void _import() {
    //Show progress
    if (importer.done || importer.busy) {
      openPage(context, const ImporterStatusScreen());
      return;
    }

    //Pick importer dialog
    showDialog(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('Importer'.i18n),
        children: [
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: Text('Spotify v1'.i18n),
            subtitle: Text(
              'Import Spotify playlists up to 100 tracks without any login.'
                  .i18n,
            ),
            enabled: false, // Spotify reworked embedded playlist. Source format is changed and data no longer contains ISRC.
            onTap: () {
              Navigator.of(dialog).pop();
              openPage(context, const SpotifyImporterV1());
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: Text('Spotify v2'.i18n),
            subtitle: Text(
              'Import any Spotify playlist, import from own Spotify library. Requires free account.'
                  .i18n,
            ),
            onTap: () {
              Navigator.of(dialog).pop();
              openPage(context, const SpotifyImporterV2());
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final margin = context.look.margin;
    final stopped = !downloadManager.running && downloadManager.queueSize > 0;

    return RootPage(
      title: 'Library'.i18n,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stopped)
                Group(
                  children: [
                    ListTile(
                      title: Text('Downloads'.i18n),
                      leading: const LeadingIcon(Icons.download_rounded),
                      subtitle: Text(
                        'Downloading is currently stopped, click here to resume.'
                            .i18n,
                      ),
                      trailing: const Icon(Icons.play_arrow_rounded),
                      onTap: () {
                        downloadManager.start();
                        openPage(context, const DownloadsScreen());
                      },
                    ),
                  ],
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 4, margin, 14),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(54),
                  ),
                  onPressed: _shuffle,
                  icon: _shuffling
                      ? SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: c.onPrimary,
                          ),
                        )
                      : const Icon(Icons.shuffle_rounded),
                  label: Text('Shuffle'.i18n),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: margin),
                child: LayoutBuilder(
                  builder: (context, box) {
                    final columns = box.maxWidth > 620 ? 4 : 2;
                    final width =
                        ((box.maxWidth - 12 * (columns - 1)) / columns)
                            .floorToDouble();
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final (icon, title, page) in [
                          (
                            Icons.music_note_rounded,
                            'Tracks'.i18n,
                            const LibraryTracks(),
                          ),
                          (
                            Icons.album_rounded,
                            'Albums'.i18n,
                            const LibraryAlbums(),
                          ),
                          (
                            Icons.person_rounded,
                            'Artists'.i18n,
                            const LibraryArtists(),
                          ),
                          (
                            Icons.queue_music_rounded,
                            'Playlists'.i18n,
                            const LibraryPlaylists(),
                          ),
                        ])
                          _LibraryCard(
                            icon,
                            title,
                            width: width,
                            onTap: () => openPage(context, page),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              Group(
                children: [
                  ListTile(
                    title: Text('History'.i18n),
                    leading: const LeadingIcon(Icons.history_rounded),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => openPage(context, const HistoryScreen()),
                  ),
                  ListTile(
                    title: Text('Import'.i18n),
                    leading: const LeadingIcon(Icons.move_to_inbox_rounded),
                    subtitle: Text('Import playlists from Spotify'.i18n),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _import,
                  ),
                  const _Statistics(),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LibraryCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final double width;
  final VoidCallback onTap;
  const _LibraryCard(
    this.icon,
    this.title, {
    required this.width,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.secondaryContainer,
      shape: rounded(context.look.cardRadius + 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 30, color: c.primary),
                const SizedBox(height: 18),
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium!.copyWith(
                    color: c.onSecondaryContainer,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Statistics extends StatefulWidget {
  const _Statistics();

  @override
  State<_Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<_Statistics> {
  Future<List<String>>? _stats;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text('Statistics'.i18n),
    leading: const LeadingIcon(Icons.bar_chart_rounded),
    onExpansionChanged: (open) {
      if (open) setState(() => _stats = downloadManager.getStats());
    },
    children: [
      FutureBuilder(
        future: _stats,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const ErrorScreen();
          if (!snapshot.hasData) return const Loading();
          final data = snapshot.data!;
          return Column(
            children: [
              for (final (i, name) in [
                'Offline tracks'.i18n,
                'Offline albums'.i18n,
                'Offline playlists'.i18n,
                'Offline size'.i18n,
                'Free space'.i18n,
              ].indexed)
                ListTile(
                  contentPadding: const EdgeInsets.fromLTRB(70, 0, 20, 0),
                  minTileHeight: 44,
                  title: Text(name),
                  trailing: Text(data[i], style: context.texts.labelLarge),
                ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    ],
  );
}

/// A list of the library with its title, a scrollbar to drag and room at the
/// bottom
class _LibraryPage extends StatelessWidget {
  final String title;
  final ScrollController controller;
  final List<Widget> slivers;
  final List<Widget> actions;
  const _LibraryPage(
    this.title, {
    required this.controller,
    required this.slivers,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: FreezerAppBar(title, actions: actions),
    body: Scrollbar(
      controller: controller,
      interactive: true,
      child: SideSafe(
        child: CustomScrollView(
          controller: controller,
          slivers: [...slivers, const BottomGap.sliver()],
        ),
      ),
    ),
  );
}

class LibraryTracks extends StatefulWidget {
  const LibraryTracks({super.key});

  @override
  _LibraryTracksState createState() => _LibraryTracksState();
}

class _LibraryTracksState extends State<LibraryTracks> {
  bool _isLoading = false;
  bool _isLoadingTracks = false;
  final ScrollController _scrollController = ScrollController();
  List<Track> tracks = [];
  List<Track> allTracks = [];
  int? trackCount;
  Sorting _sort = Sorting(sourceType: SortSourceTypes.TRACKS);

  Playlist get _playlist => Playlist(id: deezerAPI.favoritesPlaylistId);

  List<Track> get _sorted {
    List<Track> tcopy = List.from(tracks);
    tcopy.sort((a, b) => a.addedDate!.compareTo(b.addedDate!));
    switch (_sort.type) {
      case SortType.ALPHABETIC:
        tcopy.sort((a, b) => a.title!.compareTo(b.title!));
        break;
      case SortType.ARTIST:
        tcopy.sort(
          (a, b) => a.artists![0].name!.toLowerCase().compareTo(
            b.artists![0].name!.toLowerCase(),
          ),
        );
        break;
      case SortType.DEFAULT:
      default:
        break;
    }
    //Reverse
    if (_sort.reverse) return tcopy.reversed.toList();
    return tcopy;
  }

  Future _reverse() async {
    setState(() => _sort.reverse = !_sort.reverse);
    await saveSorting(_sort);
    //Preload for sorting
    if (tracks.length < (trackCount ?? 0)) _loadFull();
  }

  Future _setSort(SortType type) async {
    //Preload for sorting
    if (tracks.length < (trackCount ?? 0)) await _loadFull();
    if (!mounted) return;
    setState(() => _sort.type = type);
    await saveSorting(_sort);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future _load() async {
    //Already loaded
    if (trackCount != null && (tracks.length >= (trackCount ?? 0))) {
      //Update favorite tracks cache when fully loaded
      if (cache.libraryTracks?.length != trackCount) {
        if (mounted) {
          setState(() {
            cache.libraryTracks = tracks.map((t) => t.id!).toList();
          });
          await cache.save();
        }
      }
      return;
    }

    List<ConnectivityResult> connectivity = await Connectivity()
        .checkConnectivity();
    if (connectivity.isNotEmpty &&
        !connectivity.contains(ConnectivityResult.none)) {
      if (mounted) setState(() => _isLoading = true);
      int pos = tracks.length;

      if (tracks.isEmpty) {
        //Load tracks as a playlist
        Playlist? favPlaylist;
        try {
          favPlaylist = await deezerAPI.playlist(
            deezerAPI.favoritesPlaylistId ?? '',
          );
        } catch (e) {
          if (kDebugMode) {
            print(e);
          }
        }
        //Error loading
        if (favPlaylist == null) {
          if (mounted) setState(() => _isLoading = false);
          return;
        }
        //Update
        if (mounted) {
          setState(() {
            trackCount = favPlaylist!.trackCount;
            if (tracks.isEmpty) tracks = favPlaylist.tracks!;
            _makeFavorite();
            _isLoading = false;
          });
        }
        return;
      }

      //Load another page of tracks from deezer
      if (_isLoadingTracks) return;
      _isLoadingTracks = true;

      List<Track>? t;
      try {
        t = await deezerAPI.playlistTracksPage(
          deezerAPI.favoritesPlaylistId ?? '',
          pos,
        );
      } catch (e) {
        if (kDebugMode) {
          print(e);
        }
      }
      //On error load offline
      if (t == null) {
        await _loadOffline();
        return;
      }
      if (mounted) {
        setState(() {
          tracks.addAll(t!);
          _makeFavorite();
          _isLoading = false;
          _isLoadingTracks = false;
        });
      }
    }
  }

  //Load all tracks
  Future _loadFull() async {
    if (tracks.isEmpty || tracks.length < (trackCount ?? 0)) {
      Playlist? p;
      try {
        p = await deezerAPI.fullPlaylist(deezerAPI.favoritesPlaylistId ?? '');
      } catch (e) {
        if (kDebugMode) {
          print(e);
        }
      }
      if (mounted && p != null) {
        setState(() {
          tracks = p!.tracks!;
          trackCount = p.trackCount;
        });
      }
    }
  }

  Future _loadOffline() async {
    Playlist? p = await downloadManager.getOfflinePlaylist(
      deezerAPI.favoritesPlaylistId ?? '',
    );
    if (mounted) {
      setState(() {
        tracks = p?.tracks ?? [];
      });
    }
  }

  Future _loadAllOffline() async {
    List<Track> tracks = await downloadManager.allOfflineTracks();
    if (mounted) {
      setState(() {
        allTracks = tracks;
      });
    }
  }

  //Update tracks with favorite true
  void _makeFavorite() {
    for (int i = 0; i < tracks.length; i++) {
      tracks[i].favorite = true;
    }
  }

  @override
  void initState() {
    _scrollController.addListener(() {
      //Load more tracks on scroll
      double off = _scrollController.position.maxScrollExtent * 0.90;
      if (_scrollController.position.pixels > off) _load();
    });

    _load();
    //Load all offline tracks
    _loadAllOffline();

    //Load sorting
    int? index = Sorting.index(SortSourceTypes.TRACKS);
    if (index != null) {
      if (mounted) setState(() => _sort = cache.sorts[index]);
    }

    if (_sort.type != SortType.DEFAULT || _sort.reverse) _loadFull();

    super.initState();
  }

  void _play(List<Track> list, Track t) =>
      GetIt.I<AudioPlayerHandler>().playFromTrackList(
        list,
        t.id!,
        QueueSource(
          id: deezerAPI.favoritesPlaylistId,
          text: 'Favorites'.i18n,
          source: 'playlist',
        ),
      );

  @override
  Widget build(BuildContext context) {
    //Sorting only makes sense once every track is here
    final List<Track> list = tracks.length == (trackCount ?? 0)
        ? _sorted
        : tracks;
    final playable = list.where((t) => !t.isUnavailable).toList();
    return _LibraryPage(
      'Tracks'.i18n,
      controller: _scrollController,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              PageActions(
                onShuffle: playable.isEmpty
                    ? null
                    : () {
                        final shuffled = List.of(playable)..shuffle();
                        _play(shuffled, shuffled.first);
                      },
                onPlay: playable.isEmpty
                    ? null
                    : () => _play(list, playable.first),
                actions: [
                  MakePlaylistOffline(_playlist),
                  ActionButton(
                    Icons.download_rounded,
                    'Download'.i18n,
                    onPressed: () async {
                      if (await downloadManager.addOfflinePlaylist(
                            _playlist,
                            private: false,
                          ) !=
                          false) {
                        MenuSheet().showDownloadStartedToast();
                      }
                    },
                  ),
                ],
              ),
              SortBar(
                sort: _sort,
                types: const [
                  SortType.DEFAULT,
                  SortType.ALPHABETIC,
                  SortType.ARTIST,
                ],
                onType: _setSort,
                onReverse: _reverse,
              ),
            ],
          ),
        ),
        //Loved tracks
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (context, i) {
            final t = list[i];
            return TrackTile(
              t,
              onTap: () => _play(list, t),
              onHold: () => MenuSheet().defaultTrackMenu(
                t,
                context: context,
                onRemove: () {
                  setState(
                    () => tracks.removeWhere((track) => t.id == track.id),
                  );
                },
              ),
            );
          },
        ),
        if (_isLoading)
          SliverToBoxAdapter(
            child: list.isEmpty ? Bones.tiles(count: 8) : const Loading(),
          ),
        if (allTracks.isNotEmpty) ...[
          SliverToBoxAdapter(child: SectionTitle('All offline tracks'.i18n)),
          SliverList.builder(
            itemCount: allTracks.length,
            itemBuilder: (context, i) {
              final t = allTracks[i];
              return TrackTile(
                t,
                onTap: () => GetIt.I<AudioPlayerHandler>().playFromTrackList(
                  allTracks,
                  t.id!,
                  QueueSource(
                    id: 'allTracks',
                    text: 'All offline tracks'.i18n,
                    source: 'offline',
                  ),
                ),
                onHold: () => MenuSheet().defaultTrackMenu(t, context: context),
              );
            },
          ),
        ],
      ],
    );
  }
}

class LibraryAlbums extends StatefulWidget {
  const LibraryAlbums({super.key});

  @override
  _LibraryAlbumsState createState() => _LibraryAlbumsState();
}

class _LibraryAlbumsState extends State<LibraryAlbums> {
  Sorting _sort = Sorting(sourceType: SortSourceTypes.ALBUMS);
  final ScrollController _scrollController = ScrollController();

  Future<List<Album>> _loadOnlineAlbums() async {
    if (settings.offlineMode) return [];
    return await deezerAPI.getAlbums();
  }

  Future<List<Album>> _loadOfflineAlbums() async {
    return await downloadManager.getOfflineAlbums();
  }

  Future _reverse() async {
    setState(() => _sort.reverse = !_sort.reverse);
    await saveSorting(_sort);
  }

  Future _setSort(SortType type) async {
    setState(() => _sort.type = type);
    await saveSorting(_sort);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    //Load sorting
    int? index = Sorting.index(SortSourceTypes.ALBUMS);
    if (index != null) {
      _sort = cache.sorts[index];
    }
  }

  @override
  Widget build(BuildContext context) => _LibraryPage(
    'Albums'.i18n,
    controller: _scrollController,
    slivers: [
      SliverToBoxAdapter(
        child: SortBar(
          sort: _sort,
          types: const [
            SortType.DEFAULT,
            SortType.ALPHABETIC,
            SortType.ARTIST,
            SortType.RELEASE_DATE,
          ],
          onType: _setSort,
          onReverse: _reverse,
        ),
      ),
      AlbumList(loadAlbums: _loadOnlineAlbums, sort: _sort),
      AlbumList(loadAlbums: _loadOfflineAlbums, sort: _sort, offline: true),
    ],
  );
}

/// Albums as a grid of covers, a sliver
class AlbumList extends StatefulWidget {
  final Future<List<Album>> Function() loadAlbums;
  final Sorting sort;
  final bool offline;

  const AlbumList({
    super.key,
    required this.loadAlbums,
    required this.sort,
    this.offline = false,
  });

  @override
  _AlbumListState createState() => _AlbumListState();
}

class _AlbumListState extends State<AlbumList> {
  List<Album> _albums = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAlbums();
  }

  Future<void> _loadAlbums() async {
    setState(() => _isLoading = true);
    try {
      _albums = await widget.loadAlbums();
    } catch (e) {
      Logger.root.severe('Error loading albums: $e', StackTrace.current);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Album> get _sortedAlbums => _sortAlbums(_albums);

  List<Album> _sortAlbums(List<Album> albums) {
    List<Album> sortedAlbums = List.from(albums);
    if (sortedAlbums.isNotEmpty) {
      sortedAlbums.sort(
        (a, b) => _compareDates(a.favoriteDate, b.favoriteDate),
      );

      switch (widget.sort.type) {
        case SortType.DEFAULT:
          break;
        case SortType.ALPHABETIC:
          sortedAlbums.sort(
            (a, b) => (a.title ?? '').toLowerCase().compareTo(
              (b.title ?? '').toLowerCase(),
            ),
          );
          break;
        case SortType.ARTIST:
          sortedAlbums.sort(
            (a, b) => (a.artists?.firstOrNull?.name ?? '')
                .toLowerCase()
                .compareTo((b.artists?.firstOrNull?.name ?? '').toLowerCase()),
          );
          break;
        case SortType.RELEASE_DATE:
          sortedAlbums.sort(
            (a, b) => _compareDates(a.releaseDate, b.releaseDate),
          );
          break;
        default:
          break;
      }
    }
    return widget.sort.reverse ? sortedAlbums.reversed.toList() : sortedAlbums;
  }

  int _compareDates(String? dateA, String? dateB) {
    if (dateA == null && dateB == null) return 0;
    if (dateA == null) return 1;
    if (dateB == null) return -1;
    return DateTime.parse(dateA).compareTo(DateTime.parse(dateB));
  }

  @override
  void didUpdateWidget(covariant AlbumList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sort != widget.sort) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return SliverToBoxAdapter(
        child: widget.offline ? const SizedBox.shrink() : const Loading(),
      );
    }
    //Sort once per build, the getter copies and sorts the whole list
    final List<Album> albums = _sortedAlbums;
    final margin = context.look.margin;
    return SliverMainAxisGroup(
      slivers: [
        if (widget.offline && albums.isNotEmpty)
          SliverToBoxAdapter(child: SectionTitle('Offline albums'.i18n)),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: margin),
          sliver: SliverLayoutBuilder(
            builder: (context, box) {
              const gap = 14.0;
              final columns = (box.crossAxisExtent / 170).round().clamp(2, 8);
              final width =
                  ((box.crossAxisExtent - gap * (columns - 1)) / columns)
                      .floorToDouble();
              final scale = MediaQuery.textScalerOf(context);
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: gap,
                  mainAxisSpacing: 10,
                  mainAxisExtent: width + 21 + scale.scale(37),
                ),
                itemCount: albums.length,
                itemBuilder: (context, i) {
                  final album = albums[i];
                  return AlbumCard(
                    album,
                    width: width,
                    onTap: () => openPage(context, AlbumDetails(album)),
                    onHold: () => MenuSheet().defaultAlbumMenu(
                      album,
                      context: context,
                      onRemove: () => setState(() => _albums.remove(album)),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class LibraryArtists extends StatefulWidget {
  const LibraryArtists({super.key});

  @override
  _LibraryArtistsState createState() => _LibraryArtistsState();
}

class _LibraryArtistsState extends State<LibraryArtists> {
  List<Artist> _artists = [];
  Sorting _sort = Sorting(sourceType: SortSourceTypes.ARTISTS);
  bool _loading = true;
  bool _error = false;
  final ScrollController _scrollController = ScrollController();

  List<Artist> get _sorted {
    List<Artist> artists = List.from(_artists);
    if (artists.isNotEmpty) {
      artists.sort((a, b) => a.favoriteDate!.compareTo(b.favoriteDate!));
      switch (_sort.type) {
        case SortType.DEFAULT:
          break;
        case SortType.POPULARITY:
          artists.sort((a, b) => b.fans! - a.fans!);
          break;
        case SortType.ALPHABETIC:
          artists.sort(
            (a, b) => a.name!.toLowerCase().compareTo(b.name!.toLowerCase()),
          );
          break;
        default:
          break;
      }
    }
    //Reverse
    if (_sort.reverse) return artists.reversed.toList();
    return artists;
  }

  //Load data
  Future _load() async {
    if (mounted) setState(() => _loading = true);
    //Fetch
    List<Artist>? data;
    try {
      data = await deezerAPI.getArtists();
    } catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }
    //Update UI
    if (mounted) {
      setState(() {
        if (data != null) {
          _artists = data;
        } else {
          _error = true;
        }
        _loading = false;
      });
    }
  }

  Future _reverse() async {
    setState(() => _sort.reverse = !_sort.reverse);
    await saveSorting(_sort);
  }

  Future _setSort(SortType type) async {
    setState(() => _sort.type = type);
    await saveSorting(_sort);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    //Restore sort
    int? index = Sorting.index(SortSourceTypes.ARTISTS);
    if (index != null) {
      _sort = cache.sorts[index];
    }

    _load();
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    //Sort once per build, the getter copies and sorts the whole list
    final List<Artist> list = _sorted;
    return _LibraryPage(
      'Artists'.i18n,
      controller: _scrollController,
      slivers: [
        SliverToBoxAdapter(
          child: SortBar(
            sort: _sort,
            types: const [
              SortType.DEFAULT,
              SortType.ALPHABETIC,
              SortType.POPULARITY,
            ],
            onType: _setSort,
            onReverse: _reverse,
          ),
        ),
        if (_loading) SliverToBoxAdapter(child: Bones.tiles(count: 8)),
        if (_error) const SliverToBoxAdapter(child: ErrorScreen()),
        if (!_loading && !_error)
          SliverList.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final a = list[i];
              return ArtistHorizontalTile(
                a,
                onTap: () => openPage(context, ArtistDetails(a)),
                onHold: () => MenuSheet().defaultArtistMenu(
                  a,
                  context: context,
                  onRemove: () => setState(() => _artists.remove(a)),
                ),
              );
            },
          ),
      ],
    );
  }
}

class LibraryPlaylists extends StatefulWidget {
  const LibraryPlaylists({super.key});

  @override
  _LibraryPlaylistsState createState() => _LibraryPlaylistsState();
}

class _LibraryPlaylistsState extends State<LibraryPlaylists> {
  List<Playlist>? _playlists;
  Sorting _sort = Sorting(sourceType: SortSourceTypes.PLAYLISTS);
  final ScrollController _scrollController = ScrollController();
  bool _error = false;
  String _filter = '';
  final Future<List<Playlist>> _offline = downloadManager.getOfflinePlaylists();

  List<Playlist> get _sorted {
    List<Playlist> playlists = List.from(
      (_playlists ?? []).where(
        (p) => p.title!.toLowerCase().contains(_filter.toLowerCase()),
      ),
    );
    switch (_sort.type) {
      case SortType.DEFAULT:
        break;
      case SortType.USER:
        playlists.sort(
          (a, b) => (a.user?.name ?? deezerAPI.userName!)
              .toLowerCase()
              .compareTo((b.user?.name ?? deezerAPI.userName!).toLowerCase()),
        );
        break;
      case SortType.TRACK_COUNT:
        playlists.sort((a, b) => b.trackCount! - a.trackCount!);
        break;
      case SortType.ALPHABETIC:
        playlists.sort(
          (a, b) => a.title!.toLowerCase().compareTo(b.title!.toLowerCase()),
        );
        break;
      default:
        break;
    }
    if (_sort.reverse) return playlists.reversed.toList();
    return playlists;
  }

  Future _load() async {
    if (!settings.offlineMode) {
      try {
        List<Playlist> playlists = await deezerAPI.getPlaylists();
        if (mounted) setState(() => _playlists = playlists);
      } catch (e) {
        Logger.root.severe('Error loading playlists: $e');
        if (mounted) setState(() => _error = true);
      }
    }
  }

  Future _reverse() async {
    setState(() => _sort.reverse = !_sort.reverse);
    await saveSorting(_sort);
  }

  Future _setSort(SortType type) async {
    setState(() => _sort.type = type);
    await saveSorting(_sort);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    //Restore sort
    int? index = Sorting.index(SortSourceTypes.PLAYLISTS);
    if (index != null) {
      _sort = cache.sorts[index];
    }

    _load();
    super.initState();
  }

  Future _create() async {
    if (settings.offlineMode) {
      Fluttertoast.showToast(
        msg: 'Cannot create playlists in offline mode'.i18n,
        gravity: ToastGravity.BOTTOM,
      );
      return;
    }
    await MenuSheet().createPlaylist(context);
    await _load();
  }

  Playlist get favoritesPlaylist => Playlist(
    id: deezerAPI.favoritesPlaylistId,
    title: 'Favorites'.i18n,
    user: User(name: deezerAPI.userName),
    image: ImageDetails(thumbUrl: 'assets/favorites_thumb.jpg'),
    tracks: [],
    trackCount: 1,
    duration: const Duration(seconds: 0),
  );

  @override
  Widget build(BuildContext context) {
    //Sort once per build, the getter copies and sorts the whole list
    final List<Playlist> list = _sorted;
    final margin = context.look.margin;
    return _LibraryPage(
      'Playlists'.i18n,
      controller: _scrollController,
      actions: [
        IconButton(
          icon: Icon(
            Icons.playlist_add_rounded,
            semanticLabel: 'Create new playlist'.i18n,
          ),
          onPressed: _create,
        ),
      ],
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              //Search
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 2, margin, 6),
                child: TextField(
                  onChanged: (String s) => setState(() => _filter = s),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search'.i18n,
                    prefixIcon: const Icon(Icons.search_rounded),
                  ),
                ),
              ),
              SortBar(
                sort: _sort,
                types: const [
                  SortType.DEFAULT,
                  SortType.USER,
                  SortType.TRACK_COUNT,
                  SortType.ALPHABETIC,
                ],
                onType: _setSort,
                onReverse: _reverse,
              ),
              ListTile(
                minTileHeight: 72,
                title: Text('Create new playlist'.i18n),
                leading: Container(
                  width: context.look.tileCover + 4,
                  height: context.look.tileCover + 4,
                  decoration: ShapeDecoration(
                    color: context.colors.secondaryContainer,
                    shape: rounded(context.look.tileRadius),
                  ),
                  child: Icon(Icons.add_rounded, color: context.colors.primary),
                ),
                onTap: _create,
              ),
              //Favorites playlist
              PlaylistTile(
                favoritesPlaylist,
                onTap: () =>
                    openPage(context, PlaylistDetails(favoritesPlaylist)),
                onHold: () => MenuSheet().defaultPlaylistMenu(
                  favoritesPlaylist..library = true,
                  context: context,
                ),
              ),
            ],
          ),
        ),
        if (!settings.offlineMode && _playlists == null)
          SliverToBoxAdapter(
            child: _error ? const ErrorScreen() : Bones.tiles(),
          ),
        SliverList.builder(
          itemCount: list.length,
          itemBuilder: (context, i) {
            final p = list[i];
            return PlaylistTile(
              p,
              onTap: () => openPage(context, PlaylistDetails(p)),
              onHold: () => MenuSheet().defaultPlaylistMenu(
                p,
                context: context,
                onRemove: () => setState(() => _playlists!.remove(p)),
                onUpdate: _load,
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          child: FutureBuilder(
            future: _offline,
            builder: (context, snapshot) {
              final playlists = snapshot.data ?? [];
              if (playlists.isEmpty) return const SizedBox.shrink();
              return Column(
                children: [
                  SectionTitle('Offline playlists'.i18n),
                  for (final p in playlists)
                    PlaylistTile(
                      p,
                      onTap: () => openPage(context, PlaylistDetails(p)),
                      onHold: () => MenuSheet().defaultPlaylistMenu(
                        p,
                        context: context,
                        onRemove: () => setState(() {
                          playlists.remove(p);
                          _playlists?.remove(p);
                        }),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  _HistoryScreenState createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = cache.history.reversed.toList();
    return _LibraryPage(
      'History'.i18n,
      controller: _scrollController,
      actions: [
        IconButton(
          icon: Icon(
            Icons.delete_sweep_rounded,
            semanticLabel: 'Clear all'.i18n,
          ),
          onPressed: () {
            setState(() => cache.history = []);
            cache.save();
          },
        ),
      ],
      slivers: [
        SliverList.builder(
          itemCount: history.length,
          itemBuilder: (context, i) => TrackTile(
            history[i],
            onTap: () => GetIt.I<AudioPlayerHandler>().playFromTrackList(
              history,
              history[i].id!,
              QueueSource(id: null, text: 'History'.i18n, source: 'history'),
            ),
            onHold: () =>
                MenuSheet().defaultTrackMenu(history[i], context: context),
          ),
        ),
      ],
    );
  }
}
