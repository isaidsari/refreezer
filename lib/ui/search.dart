import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../api/cache.dart';
import '../api/deezer.dart';
import '../api/definitions.dart';
import '../api/download.dart';
import '../service/audio_service.dart';
import '../translations.i18n.dart';
import '../ui/details_screens.dart';
import '../ui/elements.dart';
import '../ui/home_screen.dart';
import '../ui/menu.dart';
import '../utils/navigator_keys.dart';
import './error.dart';
import './tiles.dart';
import 'theme/look.dart';
import 'widgets/buttons.dart';
import 'widgets/page.dart';
import 'widgets/states.dart';

openScreenByURL(String url) async {
  DeezerLinkResponse? res = await deezerAPI.parseLink(url);
  if (res == null || res.type == null) return;

  switch (res.type!) {
    case DeezerLinkType.TRACK:
      Track t = await deezerAPI.track(res.id!);
      MenuSheet().defaultTrackMenu(
        t,
        context: mainNavigatorKey.currentContext!,
      );
      break;
    case DeezerLinkType.ALBUM:
      Album a = await deezerAPI.album(res.id!);
      mainNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => AlbumDetails(a)),
      );
      break;
    case DeezerLinkType.ARTIST:
      Artist a = await deezerAPI.artist(res.id!);
      mainNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => ArtistDetails(a)),
      );
      break;
    case DeezerLinkType.PLAYLIST:
      Playlist p = await deezerAPI.playlist(res.id!);
      mainNavigatorKey.currentState?.push(
        MaterialPageRoute(builder: (context) => PlaylistDetails(p)),
      );
      break;
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  _SearchScreenState createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  String? _query;
  bool _offline = false;
  bool _loading = false;
  final TextEditingController _controller = TextEditingController();
  final FocusNode _keyboardListenerFocusNode = FocusNode();
  final FocusNode _textFieldFocusNode = FocusNode();
  List _suggestions = [];
  bool _cancel = false;

  void _submit(BuildContext context, {String? query}) async {
    if (query != null) {
      _query = query;
    }

    //URL
    if (_query != null && _query!.startsWith('http')) {
      setState(() => _loading = true);
      try {
        await openScreenByURL(_query!);
      } catch (e) {
        if (kDebugMode) {
          print(e);
        }
      }
      if (mounted) setState(() => _loading = false);
      return;
    }

    if ((_query ?? '').trim().isEmpty) return;
    openPage(context, SearchResultsScreen(_query!, offline: _offline));
  }

  @override
  void initState() {
    _cancel = false;
    //Check for connectivity and enable offline mode
    Connectivity().checkConnectivity().then((res) {
      if (!_cancel && (res.isEmpty || res.contains(ConnectivityResult.none))) {
        setState(() {
          _offline = true;
        });
      }
    });

    super.initState();
  }

  //Load search suggestions
  Future<List?> _loadSuggestions() async {
    if (_query == null || _query!.length < 2 || _query!.startsWith('http')) {
      return null;
    }
    String q = _query!;
    await Future.delayed(const Duration(milliseconds: 300));
    if (q != _query) return null;
    //Load
    List sugg = [];
    try {
      sugg = await deezerAPI.searchSuggestions(_query!);
    } catch (e) {
      if (kDebugMode) {
        print(e);
      }
    }

    if (!_cancel) setState(() => _suggestions = sugg);
    return sugg;
  }

  Widget _removeHistoryItemWidget(int index) {
    return IconButton(
      iconSize: 20,
      icon: Icon(
        Icons.close_rounded,
        color: context.colors.onSurfaceVariant,
        semanticLabel: 'Remove'.i18n,
      ),
      onPressed: () async {
        cache.searchHistory?.removeAt(index);
        setState(() {});
        await cache.save();
      },
    );
  }

  @override
  void dispose() {
    _cancel = true;
    _textFieldFocusNode.dispose();
    _keyboardListenerFocusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _field(BuildContext context) => KeyboardListener(
    focusNode: _keyboardListenerFocusNode,
    onKeyEvent: (event) {
      // For Android TV: quit search textfield
      if (event is KeyUpEvent &&
          event.logicalKey == LogicalKeyboardKey.arrowDown) {
        _textFieldFocusNode.unfocus();
      }
    },
    child: TextField(
      controller: _controller,
      focusNode: _textFieldFocusNode,
      textInputAction: TextInputAction.search,
      onChanged: (String s) {
        setState(() {
          _query = s;
          if (s.length < 2) _suggestions = [];
        });
        _loadSuggestions();
      },
      onSubmitted: (String s) {
        _submit(context, query: s);
        _textFieldFocusNode.unfocus();
      },
      decoration: InputDecoration(
        hintText: 'Search or paste URL'.i18n,
        prefixIcon: const Icon(Icons.search_rounded),
        // Focus would move to the cross and hang there, so it can't have it
        suffixIcon: (_query ?? '').isEmpty
            ? null
            : ExcludeFocus(
                child: IconButton(
                  icon: Icon(Icons.close_rounded, semanticLabel: 'Clear'.i18n),
                  onPressed: () {
                    setState(() {
                      _suggestions = [];
                      _query = '';
                    });
                    _controller.clear();
                  },
                ),
              ),
      ),
    ),
  );

  Widget _browse(BuildContext context) {
    void channel(String title, String target) => openPage(
      context,
      ChannelScreen(
        title: title,
        channel: DeezerChannel(target: target),
      ),
    );
    final cards = [
      SearchBrowseCard(
        color: const Color(0xff0f8f77),
        text: 'Flow'.i18n,
        icon: Icons.waves_rounded,
        // No channel for Flow...
        onTap: () => GetIt.I<AudioPlayerHandler>().playFromSmartTrackList(
          SmartTrackList(id: 'flow'),
        ),
      ),
      SearchBrowseCard(
        color: const Color(0xff7c42bb),
        text: 'Shows'.i18n,
        icon: Icons.podcasts_rounded,
        onTap: () => channel('Shows'.i18n, 'shows'),
      ),
      SearchBrowseCard(
        color: const Color(0xffc93b52),
        text: 'Charts'.i18n,
        icon: Icons.trending_up_rounded,
        onTap: () => channel('Charts'.i18n, 'channels/charts'),
      ),
      SearchBrowseCard(
        color: const Color(0xff2c4ea7),
        text: 'Browse'.i18n,
        icon: Icons.explore_rounded,
        onTap: () => channel('Browse'.i18n, 'channels/explore'),
      ),
    ];
    final margin = context.look.margin;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: LayoutBuilder(
        builder: (context, box) {
          final columns = box.maxWidth > 620 ? 4 : 2;
          final width = ((box.maxWidth - 12 * (columns - 1)) / columns)
              .floorToDouble();
          return Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final card in cards) SizedBox(width: width, child: card),
            ],
          );
        },
      ),
    );
  }

  Widget _historyItem(BuildContext context, int i) {
    dynamic data = cache.searchHistory![i].data;
    switch (cache.searchHistory![i].type) {
      case SearchHistoryItemType.TRACK:
        return TrackTile(
          data,
          onTap: () {
            List<Track> queue = cache.searchHistory!
                .where((h) => h.type == SearchHistoryItemType.TRACK)
                .map<Track>((t) => t.data)
                .toList();
            GetIt.I<AudioPlayerHandler>().playFromTrackList(
              queue,
              data.id,
              QueueSource(
                text: 'Search history'.i18n,
                source: 'searchhistory',
                id: 'searchhistory',
              ),
            );
          },
          onHold: () => MenuSheet().defaultTrackMenu(data, context: context),
          trailing: _removeHistoryItemWidget(i),
        );
      case SearchHistoryItemType.ALBUM:
        return AlbumTile(
          data,
          onTap: () => openPage(context, AlbumDetails(data)),
          onHold: () => MenuSheet().defaultAlbumMenu(data, context: context),
          trailing: _removeHistoryItemWidget(i),
        );
      case SearchHistoryItemType.ARTIST:
        return ArtistHorizontalTile(
          data,
          onTap: () => openPage(context, ArtistDetails(data)),
          onHold: () => MenuSheet().defaultArtistMenu(data, context: context),
          trailing: _removeHistoryItemWidget(i),
        );
      case SearchHistoryItemType.PLAYLIST:
        return PlaylistTile(
          data,
          onTap: () => openPage(context, PlaylistDetails(data)),
          onHold: () => MenuSheet().defaultPlaylistMenu(data, context: context),
          trailing: _removeHistoryItemWidget(i),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final look = context.look;
    final history = cache.searchHistory ?? [];
    final typing = (_query ?? '').length >= 2;

    return RootPage(
      title: 'Search'.i18n,
      slivers: [
        SliverToBoxAdapter(
          child: FocusScope(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(look.margin, 4, look.margin, 6),
                  child: _field(context),
                ),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: look.margin),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PickChip(
                      'Offline search'.i18n,
                      icon: Icons.offline_pin_outlined,
                      selected: _offline,
                      onSelected: (v) => setState(() => _offline = v),
                    ),
                  ),
                ),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: LinearProgressIndicator(),
                  ),

                //Suggestions
                if (typing)
                  for (final suggestion in _suggestions)
                    ListTile(
                      title: Text(suggestion),
                      leading: const Icon(Icons.search_rounded),
                      trailing: const Icon(Icons.north_west_rounded, size: 18),
                      onTap: () {
                        _controller.text = suggestion;
                        setState(() => _query = suggestion);
                        _submit(context);
                      },
                    ),

                //"Browse" Cards
                if (!typing) ...[
                  SectionTitle('Quick access'.i18n, top: 12),
                  _browse(context),
                ],

                //History
                if (!typing && history.isNotEmpty) ...[
                  SectionTitle(
                    'Search history'.i18n,
                    trailing: TextButton(
                      child: Text('Clear'.i18n),
                      onPressed: () {
                        cache.searchHistory = [];
                        cache.save();
                        setState(() {});
                      },
                    ),
                  ),
                  for (int i = 0; i < history.length && i < 10; i++)
                    _historyItem(context, i),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SearchBrowseCard extends StatelessWidget {
  final Color color;
  final IconData icon;
  final VoidCallback onTap;
  final String text;
  const SearchBrowseCard({
    super.key,
    required this.color,
    required this.onTap,
    required this.text,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: rounded(context.look.cardRadius + 2),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 84,
          child: Stack(
            children: [
              Positioned(
                right: -12,
                bottom: -14,
                child: Icon(
                  icon,
                  size: 78,
                  color: Colors.white.withValues(alpha: .2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleMedium!.copyWith(
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SearchResultsScreen extends StatefulWidget {
  final String query;
  final bool? offline;

  const SearchResultsScreen(this.query, {super.key, this.offline});

  @override
  State<SearchResultsScreen> createState() => _SearchResultsScreenState();
}

class _SearchResultsScreenState extends State<SearchResultsScreen> {
  late final Future<SearchResults> _results = _search();

  Future<SearchResults> _search() async {
    if (widget.offline ?? false) {
      return await downloadManager.search(widget.query);
    }
    return await deezerAPI.search(widget.query);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: FreezerAppBar(widget.query),
      body: SideSafe(
        child: FutureBuilder<SearchResults>(
          future: _results,
          builder: (context, snapshot) {
            if (snapshot.hasError) return const ErrorScreen();
            if (!snapshot.hasData) {
              return SingleChildScrollView(child: Bones.tiles(count: 9));
            }
            final results = snapshot.data!;
            if (results.empty) {
              return EmptyState(Icons.search_off_rounded, 'No results!'.i18n);
            }
            return _list(context, results);
          },
        ),
      ),
    );
  }

  Widget _list(BuildContext context, SearchResults results) {
    final tracks = results.tracks ?? [];
    final albums = results.albums ?? [];
    final artists = results.artists ?? [];
    final playlists = results.playlists ?? [];
    final shows = results.shows ?? [];
    final episodes = results.episodes ?? [];

    return ListView(
      padding: EdgeInsets.only(bottom: BottomGap.of(context)),
      children: <Widget>[
        //Tracks
        if (tracks.isNotEmpty) ...[
          SectionTitle(
            'Tracks'.i18n,
            top: 0,
            moreLabel: 'Show all tracks'.i18n,
            onMore: () => openPage(
              context,
              TrackListScreen(
                tracks,
                QueueSource(
                  id: widget.query,
                  source: 'search',
                  text: 'Search'.i18n,
                ),
              ),
            ),
          ),
          for (final t in tracks.take(4))
            TrackTile(
              t,
              onTap: () {
                cache.addToSearchHistory(t);
                GetIt.I<AudioPlayerHandler>().playFromTrackList(
                  tracks,
                  t.id ?? '',
                  QueueSource(
                    text: 'Search'.i18n,
                    id: widget.query,
                    source: 'search',
                  ),
                );
              },
              onHold: () => MenuSheet().defaultTrackMenu(t, context: context),
            ),
        ],

        //Artists
        if (artists.isNotEmpty) ...[
          SectionTitle('Artists'.i18n),
          CardRow(
            children: [
              for (final a in artists)
                ArtistTile(
                  a,
                  onTap: () {
                    cache.addToSearchHistory(a);
                    openPage(context, ArtistDetails(a));
                  },
                  onHold: () =>
                      MenuSheet().defaultArtistMenu(a, context: context),
                ),
            ],
          ),
        ],

        //Albums
        if (albums.isNotEmpty) ...[
          SectionTitle(
            'Albums'.i18n,
            moreLabel: 'Show all albums'.i18n,
            onMore: () => openPage(context, AlbumListScreen(albums)),
          ),
          CardRow(
            children: [
              for (final a in albums.take(12))
                AlbumCard(
                  a,
                  onTap: () {
                    cache.addToSearchHistory(a);
                    openPage(context, AlbumDetails(a));
                  },
                  onHold: () =>
                      MenuSheet().defaultAlbumMenu(a, context: context),
                ),
            ],
          ),
        ],

        //Playlists
        if (playlists.isNotEmpty) ...[
          SectionTitle(
            'Playlists'.i18n,
            moreLabel: 'Show all playlists'.i18n,
            onMore: () => openPage(context, SearchResultPlaylists(playlists)),
          ),
          CardRow(
            children: [
              for (final p in playlists.take(12))
                PlaylistCardTile(
                  p,
                  onTap: () {
                    cache.addToSearchHistory(p);
                    openPage(context, PlaylistDetails(p));
                  },
                  onHold: () =>
                      MenuSheet().defaultPlaylistMenu(p, context: context),
                ),
            ],
          ),
        ],

        //Shows
        if (shows.isNotEmpty) ...[
          SectionTitle(
            'Shows'.i18n,
            moreLabel: 'Show all shows'.i18n,
            onMore: () => openPage(context, ShowListScreen(shows)),
          ),
          CardRow(
            children: [
              for (final s in shows.take(12))
                ShowCard(s, onTap: () => openPage(context, ShowScreen(s))),
            ],
          ),
        ],

        //Episodes
        if (episodes.isNotEmpty) ...[
          SectionTitle(
            'Episodes'.i18n,
            moreLabel: 'Show all episodes'.i18n,
            onMore: () => openPage(context, EpisodeListScreen(episodes)),
          ),
          for (final e in episodes.take(3)) _EpisodeResult(e),
        ],
      ],
    );
  }
}

/// Episode that isn't on the page of its show
class _EpisodeResult extends StatelessWidget {
  final ShowEpisode episode;
  const _EpisodeResult(this.episode);

  @override
  Widget build(BuildContext context) => ShowEpisodeTile(
    episode,
    trailing: IconButton(
      icon: Icon(Icons.more_vert_rounded, semanticLabel: 'Options'.i18n),
      onPressed: () => MenuSheet().defaultShowEpisodeMenu(
        episode.show!,
        episode,
        context: context,
      ),
    ),
    onTap: () async {
      //Load entire show, then play
      List<ShowEpisode> episodes = await deezerAPI.allShowEpisodes(
        episode.show!.id ?? '',
      );
      await GetIt.I<AudioPlayerHandler>().playShowEpisode(
        episode.show!,
        episodes,
        index: episodes.indexWhere((ep) => episode.id == ep.id),
      );
    },
  );
}

/// Plain list with a title
class _ListPage extends StatelessWidget {
  final String title;
  final int count;
  final Widget Function(BuildContext context, int i) builder;
  const _ListPage(this.title, {required this.count, required this.builder});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: FreezerAppBar(title),
    body: SideSafe(
      child: ListView.builder(
        padding: EdgeInsets.only(bottom: BottomGap.of(context)),
        itemCount: count,
        itemBuilder: builder,
      ),
    ),
  );
}

//List all tracks
class TrackListScreen extends StatelessWidget {
  final QueueSource queueSource;
  final List<Track> tracks;

  const TrackListScreen(this.tracks, this.queueSource, {super.key});

  @override
  Widget build(BuildContext context) => _ListPage(
    'Tracks'.i18n,
    count: tracks.length,
    builder: (context, i) => TrackTile(
      tracks[i],
      onTap: () => GetIt.I<AudioPlayerHandler>().playFromTrackList(
        tracks,
        tracks[i].id ?? '',
        queueSource,
      ),
      onHold: () => MenuSheet().defaultTrackMenu(tracks[i], context: context),
    ),
  );
}

//List all albums
class AlbumListScreen extends StatelessWidget {
  final List<Album> albums;
  const AlbumListScreen(this.albums, {super.key});

  @override
  Widget build(BuildContext context) => _ListPage(
    'Albums'.i18n,
    count: albums.length,
    builder: (context, i) => AlbumTile(
      albums[i],
      onTap: () => openPage(context, AlbumDetails(albums[i])),
      onHold: () => MenuSheet().defaultAlbumMenu(albums[i], context: context),
    ),
  );
}

class SearchResultPlaylists extends StatelessWidget {
  final List<Playlist> playlists;
  const SearchResultPlaylists(this.playlists, {super.key});

  @override
  Widget build(BuildContext context) => _ListPage(
    'Playlists'.i18n,
    count: playlists.length,
    builder: (context, i) => PlaylistTile(
      playlists[i],
      onTap: () => openPage(context, PlaylistDetails(playlists[i])),
      onHold: () =>
          MenuSheet().defaultPlaylistMenu(playlists[i], context: context),
    ),
  );
}

class ShowListScreen extends StatelessWidget {
  final List<Show> shows;
  const ShowListScreen(this.shows, {super.key});

  @override
  Widget build(BuildContext context) => _ListPage(
    'Shows'.i18n,
    count: shows.length,
    builder: (context, i) => ShowTile(
      shows[i],
      onTap: () => openPage(context, ShowScreen(shows[i])),
    ),
  );
}

class EpisodeListScreen extends StatelessWidget {
  final List<ShowEpisode> episodes;
  const EpisodeListScreen(this.episodes, {super.key});

  @override
  Widget build(BuildContext context) => _ListPage(
    'Episodes'.i18n,
    count: episodes.length,
    builder: (context, i) => _EpisodeResult(episodes[i]),
  );
}
