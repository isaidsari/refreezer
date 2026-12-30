import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:get_it/get_it.dart';

import '../api/cache.dart';
import '../api/deezer.dart';
import '../api/definitions.dart';
import '../api/download.dart';
import '../service/audio_service.dart';
import '../translations.i18n.dart';
import '../ui/elements.dart';
import '../ui/error.dart';
import '../ui/search.dart';
import 'menu.dart';
import 'theme/look.dart';
import 'tiles.dart';
import 'widgets/buttons.dart';
import 'widgets/cover_page.dart';
import 'widgets/page.dart';
import 'widgets/sorting.dart';
import 'widgets/states.dart';

void _toast(String text) => Fluttertoast.showToast(
  msg: text,
  toastLength: Toast.LENGTH_SHORT,
  gravity: ToastGravity.BOTTOM,
);

/// The tracks that can be played, in random order
List<Track> _shuffled(List<Track> tracks) =>
    tracks.where((t) => !t.isUnavailable).toList()..shuffle(Random());

/// First track that can be played
Track? _firstPlayable(List<Track> tracks) =>
    tracks.where((t) => !t.isUnavailable).firstOrNull;

class AlbumDetails extends StatefulWidget {
  final Album album;
  const AlbumDetails(this.album, {super.key});

  @override
  _AlbumDetailsState createState() => _AlbumDetailsState();
}

class _AlbumDetailsState extends State<AlbumDetails> {
  Album album = Album();
  bool _loading = true;
  bool _error = false;

  Future _loadAlbum() async {
    //Get album from API, if doesn't have tracks
    if ((album.tracks ?? []).isEmpty) {
      try {
        Album a = await deezerAPI.album(album.id ?? '');
        //Preserve library
        a.library = album.library;
        if (!mounted) return;
        setState(() => album = a);
      } catch (e) {
        if (mounted) setState(() => _error = true);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  //Get count of CDs in album
  int get cdCount {
    int c = 1;
    for (Track t in (album.tracks ?? [])) {
      if ((t.diskNumber ?? 1) > c) c = t.diskNumber!;
    }
    return c;
  }

  @override
  void initState() {
    album = widget.album;
    _loadAlbum();
    super.initState();
  }

  Future _toggleLibrary() async {
    //Add to library
    if (!(album.library ?? false)) {
      await deezerAPI.addFavoriteAlbum(album.id ?? '');
      _toast('Added to library'.i18n);
      if (mounted) setState(() => album.library = true);
      return;
    }
    //Remove
    await deezerAPI.removeAlbum(album.id ?? '');
    _toast('Album removed from library!'.i18n);
    if (mounted) setState(() => album.library = false);
  }

  void _shuffle() {
    final tracks = _shuffled(album.tracks ?? []);
    if (tracks.isEmpty) return;
    GetIt.I<AudioPlayerHandler>().playFromTrackList(
      tracks,
      tracks.first.id!,
      QueueSource(id: album.id, text: album.title, source: 'album'),
    );
  }

  Widget _tile(Track track, int number) => TrackTile(
    track,
    number: number,
    showArtist: track.artistString != album.artistString,
    onTap: () =>
        GetIt.I<AudioPlayerHandler>().playFromAlbum(album, track.id ?? ''),
    onHold: () => MenuSheet().defaultTrackMenu(track, context: context),
  );

  List<Widget> _discs() {
    final tracks = album.tracks ?? [];
    if (cdCount == 1) {
      return [
        SliverList.builder(
          itemCount: tracks.length,
          itemBuilder: (context, i) => _tile(tracks[i], i + 1),
        ),
      ];
    }
    return [
      for (int disc = 1; disc <= cdCount; disc++) ...[
        SliverToBoxAdapter(
          child: SectionTitle('Disk'.i18n + ' $disc', top: disc == 1 ? 4 : 16),
        ),
        SliverList.list(
          children: [
            for (final (i, t)
                in tracks.where((t) => (t.diskNumber ?? 1) == disc).indexed)
              _tile(t, i + 1),
          ],
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final loaded = !_loading && !_error;
    final tracks = album.tracks ?? [];
    final date = album.releaseDate ?? '';
    final artists = (album.artists ?? [])
        .where((a) => (a.id ?? '').isNotEmpty)
        .toList();
    final first = _firstPlayable(tracks);

    return CoverPage(
      cover: album.art?.full,
      thumb: album.art?.thumb,
      title: album.title ?? '',
      onMenu: () => MenuSheet().defaultAlbumMenu(album, context: context),
      byline: Byline(
        picture: artists.firstOrNull?.picture?.thumb,
        name: album.artistString,
        onTap: artists.isEmpty
            ? null
            : () => pickArtist(
                context,
                artists,
                (a) => openPage(context, ArtistDetails(a)),
              ),
        facts: [
          if (date.length >= 4) date.substring(0, 4),
          if (tracks.isNotEmpty) tracksCount(tracks.length),
          if (tracks.isNotEmpty) album.durationString,
        ],
      ),
      slivers: [
        if (_error) const SliverToBoxAdapter(child: ErrorScreen()),
        if (!_error)
          SliverToBoxAdapter(
            child: PageActions(
              onShuffle: loaded && first != null ? _shuffle : null,
              onPlay: loaded && first != null
                  ? () => GetIt.I<AudioPlayerHandler>().playFromAlbum(
                      album,
                      first.id ?? '',
                    )
                  : null,
              actions: [
                ActionButton(
                  (album.library ?? false)
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  'Library'.i18n,
                  selected: album.library ?? false,
                  onPressed: loaded ? _toggleLibrary : null,
                ),
                if (loaded) MakeAlbumOffline(album: album),
                ActionButton(
                  Icons.download_rounded,
                  'Download'.i18n,
                  onPressed: !loaded
                      ? null
                      : () async {
                          if (await downloadManager.addOfflineAlbum(
                                album,
                                private: false,
                              ) !=
                              false) {
                            MenuSheet().showDownloadStartedToast();
                          }
                        },
                ),
              ],
            ),
          ),
        if (_loading && !_error)
          SliverToBoxAdapter(child: Bones.tiles(numbers: true)),
        if (loaded) ..._discs(),
        if (loaded && (date.isNotEmpty || album.fans != null))
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                context.look.margin,
                18,
                context.look.margin,
                0,
              ),
              child: Text(
                [
                  if (date.isNotEmpty) 'Release date'.i18n + ': $date',
                  if (album.fans != null) 'Fans'.i18n + ': ${album.fansString}',
                ].join('\n'),
                style: context.texts.bodySmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class MakeAlbumOffline extends StatefulWidget {
  final Album? album;
  const MakeAlbumOffline({super.key, this.album});

  @override
  _MakeAlbumOfflineState createState() => _MakeAlbumOfflineState();
}

class _MakeAlbumOfflineState extends State<MakeAlbumOffline> {
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    downloadManager.checkOffline(album: widget.album).then((v) {
      if (mounted) setState(() => _offline = v);
    });
  }

  Future _toggle() async {
    if (!_offline) {
      setState(() => _offline = true);
      //Add to offline
      await deezerAPI.addFavoriteAlbum(widget.album?.id ?? '');
      await downloadManager.addOfflineAlbum(
        widget.album ?? Album(),
        private: true,
      );
      MenuSheet().showDownloadStartedToast();
      return;
    }
    setState(() => _offline = false);
    downloadManager.removeOfflineAlbum(widget.album?.id ?? '');
    _toast('Removed album from offline!'.i18n);
  }

  @override
  Widget build(BuildContext context) => ActionButton(
    _offline ? Icons.offline_pin_rounded : Icons.offline_pin_outlined,
    'Offline'.i18n,
    selected: _offline,
    onPressed: _toggle,
  );
}

class ArtistDetails extends StatefulWidget {
  final Artist artist;
  const ArtistDetails(this.artist, {super.key});

  @override
  _ArtistDetailsState createState() => _ArtistDetailsState();
}

class _ArtistDetailsState extends State<ArtistDetails> {
  Artist artist = Artist();
  bool _loading = true;
  bool _error = false;

  Future _loadArtist() async {
    //Load artist from api if no albums
    if (artist.albums.isEmpty) {
      try {
        Artist a = await deezerAPI.artist(artist.id ?? '');
        if (!mounted) return;
        setState(() => artist = a);
      } catch (e) {
        if (mounted) setState(() => _error = true);
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void initState() {
    artist = widget.artist;
    _loadArtist();
    super.initState();
  }

  Future _addToLibrary() async {
    await deezerAPI.addFavoriteArtist(artist.id ?? '');
    _toast('Added to library'.i18n);
    if (mounted) setState(() => artist.library = true);
  }

  Future _radio() async {
    List<Track> tracks = await deezerAPI.smartRadio(artist.id ?? '');
    if (tracks.isNotEmpty) {
      GetIt.I<AudioPlayerHandler>().playFromTrackList(
        tracks,
        tracks[0].id!,
        QueueSource(
          id: artist.id,
          text: 'Radio'.i18n + ' ${artist.name}',
          source: 'smartradio',
        ),
      );
    }
  }

  void _playTop(List<Track> tracks, Track first) =>
      GetIt.I<AudioPlayerHandler>().playFromTopTracks(
        tracks,
        first.id!,
        artist,
      );

  @override
  Widget build(BuildContext context) {
    final loaded = !_loading && !_error;
    final top = artist.topTracks;
    final first = _firstPlayable(top);
    final highlight = artist.highlight;

    return CoverPage(
      cover: artist.picture?.full,
      thumb: artist.picture?.thumb,
      title: artist.name ?? '',
      onMenu: () => MenuSheet().defaultArtistMenu(artist, context: context),
      byline: Byline(
        facts: [
          if (artist.fans != null) 'Fans'.i18n + ': ${artist.fansString}',
          if (artist.albumCount != null)
            'Albums'.i18n + ': ${artist.albumCount}',
        ],
      ),
      slivers: [
        if (_error) const SliverToBoxAdapter(child: ErrorScreen()),
        if (!_error)
          SliverToBoxAdapter(
            child: PageActions(
              onShuffle: loaded && first != null
                  ? () {
                      final tracks = _shuffled(top);
                      _playTop(tracks, tracks.first);
                    }
                  : null,
              onPlay: loaded && first != null
                  ? () => _playTop(top, first)
                  : null,
              actions: [
                ActionButton(
                  (artist.library ?? false)
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  'Library'.i18n,
                  selected: artist.library ?? false,
                  onPressed: loaded ? _addToLibrary : null,
                ),
                if (artist.radio ?? false)
                  ActionButton(
                    Icons.radio_rounded,
                    'Radio'.i18n,
                    onPressed: _radio,
                  ),
              ],
            ),
          ),
        if (_loading && !_error) SliverToBoxAdapter(child: Bones.tiles()),
        if (loaded) ...[
          //Highlight
          if (highlight != null) ...[
            SliverToBoxAdapter(
              child: SectionTitle(highlight.title ?? '', top: 6),
            ),
            if (highlight.type == ArtistHighlightType.ALBUM)
              SliverToBoxAdapter(
                child: AlbumTile(
                  highlight.data,
                  onTap: () => openPage(context, AlbumDetails(highlight.data)),
                  onHold: () => MenuSheet().defaultAlbumMenu(
                    highlight.data,
                    context: context,
                  ),
                ),
              ),
          ],
          //Top tracks
          if (top.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionTitle(
                'Top Tracks'.i18n,
                top: highlight == null ? 6 : 16,
                moreLabel: 'Show more tracks'.i18n,
                onMore: () => openPage(
                  context,
                  TrackListScreen(
                    top,
                    QueueSource(
                      id: artist.id,
                      text: 'Top'.i18n + ' ${artist.name}',
                      source: 'topTracks',
                    ),
                  ),
                ),
              ),
            ),
            SliverList.list(
              children: [
                for (final t in top.take(5))
                  TrackTile(
                    t,
                    onTap: () => _playTop(top, t),
                    onHold: () =>
                        MenuSheet().defaultTrackMenu(t, context: context),
                  ),
              ],
            ),
          ],
          //Albums
          if (artist.albums.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  SectionTitle(
                    'Top Albums'.i18n,
                    moreLabel: 'Show all albums'.i18n,
                    onMore: () =>
                        openPage(context, DiscographyScreen(artist: artist)),
                  ),
                  CardRow(
                    children: [
                      for (final a in artist.albums.take(10))
                        AlbumCard(
                          a,
                          onTap: () => openPage(context, AlbumDetails(a)),
                          onHold: () =>
                              MenuSheet().defaultAlbumMenu(a, context: context),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ShowAllTile(
                    'Show all albums'.i18n,
                    onTap: () =>
                        openPage(context, DiscographyScreen(artist: artist)),
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Ask which one, when there is more than one artist
void pickArtist(
  BuildContext context,
  List<Artist> artists,
  void Function(Artist a) open,
) {
  if (artists.length == 1) return open(artists.first);
  MenuSheet().show(context, [
    for (final a in artists)
      ArtistHorizontalTile(
        a,
        onTap: () {
          MenuSheet.close();
          open(a);
        },
      ),
  ]);
}

class DiscographyScreen extends StatefulWidget {
  final Artist artist;
  const DiscographyScreen({required this.artist, super.key});

  @override
  _DiscographyScreenState createState() => _DiscographyScreenState();
}

class _DiscographyScreenState extends State<DiscographyScreen> {
  late Artist artist;
  bool _loading = false;
  bool _error = false;
  final List<ScrollController> _controllers = [
    ScrollController(),
    ScrollController(),
    ScrollController(),
  ];

  //Offset into the raw discography, albums list is deduplicated so its length can't be used
  int _offset = 0;
  bool _hasMore = true;

  Future _load() async {
    if (!_hasMore || _loading) return;
    setState(() => _loading = true);

    //Fetch data
    List<Album> data;
    try {
      data = await deezerAPI.discographyPage(artist.id ?? '', start: _offset);
    } catch (e) {
      setState(() {
        _error = true;
        _loading = false;
      });
      return;
    }

    //Save
    setState(() {
      _offset += data.length;
      _hasMore = data.isNotEmpty && _offset < (artist.albumCount ?? 0);
      Album.mergeUnique(artist.albums, data);
      _loading = false;
    });
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void initState() {
    artist = widget.artist;

    //Lazy loading scroll
    for (var c in _controllers) {
      c.addListener(() {
        double off = c.position.maxScrollExtent * 0.85;
        if (c.position.pixels > off) _load();
      });
    }

    super.initState();
  }

  Widget _list(int tab, AlbumType type) {
    final albums = artist.albums.where((a) => a.type == type).toList();
    return ListView.builder(
      controller: _controllers[tab],
      padding: EdgeInsets.only(top: 8, bottom: BottomGap.of(context)),
      itemCount: albums.length + 1,
      itemBuilder: (context, i) {
        if (i == albums.length) {
          if (_loading) return const Loading();
          if (_error) return const ErrorScreen();
          return const SizedBox.shrink();
        }
        final a = albums[i];
        return AlbumTile(
          a,
          onTap: () => openPage(context, AlbumDetails(a)),
          onHold: () => MenuSheet().defaultAlbumMenu(a, context: context),
        );
      },
    );
  }

  //Load data if empty tabs
  void _onTab(int _) {
    final singles = artist.albums.any((a) => a.type == AlbumType.SINGLE);
    final features = artist.albums.any((a) => a.type == AlbumType.FEATURED);
    if ((!singles || !features) && !_loading) _load();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: _TabListener(
      onTab: _onTab,
      child: Scaffold(
        appBar: FreezerAppBar(
          'Discography'.i18n,
          bottom: TabBar(
            tabs: [
              Tab(text: 'Albums'.i18n),
              Tab(text: 'Singles'.i18n),
              Tab(text: 'Featured'.i18n),
            ],
          ),
        ),
        body: SideSafe(
          child: TabBarView(
            children: [
              _list(0, AlbumType.ALBUM),
              _list(1, AlbumType.SINGLE),
              _list(2, AlbumType.FEATURED),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Tells when another tab was opened
class _TabListener extends StatefulWidget {
  final ValueChanged<int> onTab;
  final Widget child;
  const _TabListener({required this.onTab, required this.child});

  @override
  State<_TabListener> createState() => _TabListenerState();
}

class _TabListenerState extends State<_TabListener> {
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = DefaultTabController.of(context);
    if (controller == _controller) return;
    _controller?.removeListener(_changed);
    _controller = controller..addListener(_changed);
  }

  void _changed() {
    if (!_controller!.indexIsChanging) widget.onTab(_controller!.index);
  }

  @override
  void dispose() {
    _controller?.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class PlaylistDetails extends StatefulWidget {
  final Playlist playlist;
  const PlaylistDetails(this.playlist, {super.key});

  @override
  _PlaylistDetailsState createState() => _PlaylistDetailsState();
}

class _PlaylistDetailsState extends State<PlaylistDetails> {
  late Playlist playlist;
  bool _loading = false;
  bool _error = false;
  late Sorting _sort;
  final ScrollController _scrollController = ScrollController();

  //Get sorted playlist
  List<Track> get sorted {
    List<Track> tracks = List.from(playlist.tracks ?? []);
    switch (_sort.type) {
      case SortType.ALPHABETIC:
        tracks.sort((a, b) => a.title!.compareTo(b.title!));
        break;
      case SortType.ARTIST:
        tracks.sort(
          (a, b) => a.artists![0].name!.toLowerCase().compareTo(
            b.artists![0].name!.toLowerCase(),
          ),
        );
        break;
      case SortType.DATE_ADDED:
        tracks.sort((a, b) => (a.addedDate ?? 0) - (b.addedDate ?? 0));
        break;
      case SortType.DEFAULT:
      default:
        break;
    }
    //Reverse
    if (_sort.reverse) return tracks.reversed.toList();
    return tracks;
  }

  //Load tracks from api
  void _loadTracks() async {
    // Got all tracks, return
    if (_loading ||
        playlist.tracks!.length >=
            (playlist.trackCount ?? playlist.tracks!.length))
      return;

    setState(() => _loading = true);
    int pos = playlist.tracks!.length;
    //Get another page of tracks
    List<Track> tracks;
    try {
      tracks = await deezerAPI.playlistTracksPage(playlist.id!, pos, nb: 25);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = true;
          _loading = false;
        });
      }
      return;
    }

    if (!mounted) return;
    setState(() {
      playlist.tracks!.addAll(tracks);
      _loading = false;
    });
  }

  //Load cached playlist sorting
  void _restoreSort() async {
    //Find index
    int? index = Sorting.index(SortSourceTypes.PLAYLIST, id: playlist.id);
    if (index == null) return;

    //Preload tracks
    if (playlist.tracks!.length < (playlist.trackCount ?? 0)) {
      playlist = await deezerAPI.fullPlaylist(playlist.id!);
    }
    if (mounted) setState(() => _sort = cache.sorts[index]);
  }

  //Sorting needs the whole playlist
  Future _loadAll() async {
    if (playlist.tracks!.length < (playlist.trackCount ?? 0)) {
      final full = await deezerAPI.fullPlaylist(playlist.id!);
      if (mounted) setState(() => playlist = full);
    }
  }

  Future _reverse() async {
    setState(() => _sort.reverse = !_sort.reverse);
    await saveSorting(_sort);
    await _loadAll();
  }

  Future _setSort(SortType type) async {
    await _loadAll();
    if (!mounted) return;
    setState(() => _sort.type = type);
    await saveSorting(_sort);
  }

  @override
  void initState() {
    playlist = widget.playlist;
    playlist.tracks ??= [];
    _sort = Sorting(sourceType: SortSourceTypes.PLAYLIST, id: playlist.id);
    //If scrolled past 90% load next tracks
    _scrollController.addListener(() {
      double off = _scrollController.position.maxScrollExtent * 0.90;
      if (_scrollController.position.pixels > off) {
        _loadTracks();
      }
    });
    // Initial load if no tracks
    if (playlist.tracks!.isEmpty) {
      //Get correct metadata
      setState(() => _loading = true);
      deezerAPI
          .playlist(playlist.id!, nb: 25)
          .then((Playlist p) {
            if (!mounted) return;
            setState(() {
              playlist = p;
              _loading = false;
            });
          })
          .catchError((e) {
            if (mounted) {
              setState(() {
                _error = true;
                _loading = false;
              });
            }
          });
    }

    _restoreSort();

    super.initState();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future _toggleLibrary() async {
    //Add to library
    if (!(playlist.library ?? false)) {
      await deezerAPI.addPlaylist(playlist.id!);
      _toast('Added to library'.i18n);
      if (mounted) setState(() => playlist.library = true);
      return;
    }
    //Remove
    await deezerAPI.removePlaylist(playlist.id!);
    _toast('Playlist removed from library!'.i18n);
    if (mounted) setState(() => playlist.library = false);
  }

  void _play(List<Track> tracks, Track first) =>
      GetIt.I<AudioPlayerHandler>().playFromPlaylist(
        Playlist(title: playlist.title, id: playlist.id, tracks: tracks),
        first.id!,
      );

  @override
  Widget build(BuildContext context) {
    //Sort once per build, the getter copies and sorts the whole list
    final List<Track> tracks = sorted;
    final first = _firstPlayable(tracks);
    final margin = context.look.margin;
    final description = playlist.description ?? '';

    return CoverPage(
      controller: _scrollController,
      cover: playlist.image?.full,
      thumb: playlist.image?.thumb,
      title: playlist.title ?? '',
      onMenu: () => MenuSheet().defaultPlaylistMenu(playlist, context: context),
      byline: Byline(
        name: playlist.user?.name,
        facts: [
          tracksCount(playlist.trackCount ?? tracks.length),
          if ((playlist.duration ?? Duration.zero) > Duration.zero)
            playlist.durationString,
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (description.isNotEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(margin, 10, margin, 0),
                  child: Text(
                    description,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodyMedium!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              PageActions(
                onShuffle: first == null
                    ? null
                    : () {
                        final shuffled = _shuffled(tracks);
                        _play(shuffled, shuffled.first);
                      },
                onPlay: first == null ? null : () => _play(tracks, first),
                actions: [
                  if (playlist.user?.name != deezerAPI.userName)
                    ActionButton(
                      (playlist.library ?? false)
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      'Library'.i18n,
                      selected: playlist.library ?? false,
                      onPressed: _toggleLibrary,
                    ),
                  MakePlaylistOffline(playlist),
                  ActionButton(
                    Icons.download_rounded,
                    'Download'.i18n,
                    onPressed: () async {
                      if (await downloadManager.addOfflinePlaylist(
                            playlist,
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
                  SortType.DATE_ADDED,
                ],
                onType: _setSort,
                onReverse: _reverse,
              ),
            ],
          ),
        ),
        SliverList.builder(
          itemCount: tracks.length,
          itemBuilder: (context, i) {
            final t = tracks[i];
            return TrackTile(
              t,
              onTap: () => _play(tracks, t),
              onHold: () {
                MenuSheet m = MenuSheet();
                m.defaultTrackMenu(
                  t,
                  context: context,
                  options: [
                    if (playlist.user?.id == deezerAPI.userId)
                      m.removeFromPlaylist(t, playlist, context),
                  ],
                );
              },
            );
          },
        ),
        if (_loading)
          SliverToBoxAdapter(
            child: tracks.isEmpty ? Bones.tiles() : const Loading(),
          ),
        if (_error) const SliverToBoxAdapter(child: ErrorScreen()),
      ],
    );
  }
}

class MakePlaylistOffline extends StatefulWidget {
  final Playlist playlist;
  const MakePlaylistOffline(this.playlist, {super.key});

  @override
  _MakePlaylistOfflineState createState() => _MakePlaylistOfflineState();
}

class _MakePlaylistOfflineState extends State<MakePlaylistOffline> {
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    downloadManager.checkOffline(playlist: widget.playlist).then((v) {
      if (mounted) setState(() => _offline = v);
    });
  }

  Future _toggle() async {
    if (!_offline) {
      setState(() => _offline = true);
      //Add to offline
      if (widget.playlist.user?.id != deezerAPI.userId) {
        await deezerAPI.addPlaylist(widget.playlist.id!);
      }
      downloadManager.addOfflinePlaylist(widget.playlist, private: true);
      MenuSheet().showDownloadStartedToast();
      return;
    }
    setState(() => _offline = false);
    downloadManager.removeOfflinePlaylist(widget.playlist.id!);
    _toast('Playlist removed from offline!'.i18n);
  }

  @override
  Widget build(BuildContext context) => ActionButton(
    _offline ? Icons.offline_pin_rounded : Icons.offline_pin_outlined,
    'Offline'.i18n,
    selected: _offline,
    onPressed: _toggle,
  );
}

class ShowScreen extends StatefulWidget {
  final Show show;
  const ShowScreen(this.show, {super.key});

  @override
  _ShowScreenState createState() => _ShowScreenState();
}

class _ShowScreenState extends State<ShowScreen> {
  late Show _show;
  bool _loading = true;
  bool _error = false;
  List<ShowEpisode> _episodes = [];

  Future _load() async {
    //Fetch
    List<ShowEpisode> e;
    try {
      e = await deezerAPI.allShowEpisodes(_show.id!);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = true;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _episodes = e;
      _loading = false;
    });
  }

  @override
  void initState() {
    _show = widget.show;
    _load();
    super.initState();
  }

  @override
  Widget build(BuildContext context) => CoverPage(
    cover: _show.art?.full,
    thumb: _show.art?.thumb,
    title: _show.name ?? '',
    byline: (_show.description ?? '').isEmpty
        ? null
        : Text(
            _show.description!,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: context.texts.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
    slivers: [
      SliverToBoxAdapter(
        child: SectionTitle(
          'Episodes'.i18n,
          trailing: _episodes.isEmpty
              ? null
              : Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    '${_episodes.length}',
                    style: context.texts.labelMedium!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
        ),
      ),
      if (_error) const SliverToBoxAdapter(child: ErrorScreen()),
      if (_loading) SliverToBoxAdapter(child: Bones.tiles(numbers: true)),
      SliverList.builder(
        itemCount: _episodes.length,
        itemBuilder: (context, i) => ShowEpisodeTile(
          _episodes[i],
          trailing: IconButton(
            icon: Icon(Icons.more_vert_rounded, semanticLabel: 'Options'.i18n),
            onPressed: () => MenuSheet().defaultShowEpisodeMenu(
              _show,
              _episodes[i],
              context: context,
            ),
          ),
          onTap: () => GetIt.I<AudioPlayerHandler>().playShowEpisode(
            _show,
            _episodes,
            index: i,
          ),
        ),
      ),
    ],
  );
}
