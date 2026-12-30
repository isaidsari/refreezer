// Fake backend for rendering the real screens without a phone or a Deezer account.
// The covers in test/art are generated shapes.
import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;

import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/local.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:just_audio/just_audio.dart' show LoopMode;
import 'package:refreezer/api/cache.dart';
import 'package:refreezer/api/deezer.dart';
import 'package:refreezer/api/definitions.dart';
import 'package:refreezer/api/download.dart';
import 'package:refreezer/service/audio_service.dart';
import 'package:refreezer/settings.dart';
import 'package:rxdart/rxdart.dart';

String artDir = io.Platform.environment['ART_DIR'] ?? 'test/art';

class FakeCacheManager extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(String url,
      {String? key, Map<String, String>? headers, bool withProgress = false}) {
    final name = url.split('/').last;
    return Stream.value(FileInfo(const LocalFileSystem().file('$artDir/$name'),
        FileSource.Cache, DateTime(2100), url));
  }
}

ImageDetails img(String n) => ImageDetails(
    fullUrl: 'https://img.test/$n.jpg', thumbUrl: 'https://img.test/$n.jpg');

final artists = [
  Artist(id: '1', name: 'Mavi Saat', picture: img('p2'), fans: 184230, albumCount: 9, library: true, radio: true, favoriteDate: '2024-01-01'),
  Artist(id: '2', name: 'Deniz Aras', picture: img('p1'), fans: 92110, albumCount: 5, library: true, favoriteDate: '2024-02-01'),
  Artist(id: '3', name: 'Kuzey Işığı', picture: img('p0'), fans: 40211, albumCount: 7, library: true, favoriteDate: '2024-03-01'),
  Artist(id: '4', name: 'Ağaç Ev', picture: img('p3'), fans: 12044, albumCount: 3, library: true, favoriteDate: '2024-04-01'),
];

Artist slim(Artist a) => Artist(id: a.id, name: a.name, picture: a.picture);

final albums = [
  mkAlbum('10', 'Gece Vapuru', 0, 'a0', '2026-10-16'),
  mkAlbum('11', 'Turuncu Oda', 1, 'a1', '2026-05-02'),
  mkAlbum('12', 'Yaprak Arası', 3, 'a2', '2025-11-20'),
  mkAlbum('13', 'Üşüyen Işık', 1, 'a3', '2025-03-07'),
  mkAlbum('14', 'Çizgisiz Defter', 2, 'a4', '2024-09-13'),
  mkAlbum('15', 'Neon Şehir', 2, 'a5', '2024-02-23'),
  mkAlbum('16', 'Kum Saati', 0, 'a6', '2023-08-11'),
  mkAlbum('17', 'Kareli', 3, 'a7', '2022-06-17'),
  mkAlbum('18', 'Buzul', 2, 'a8', '2021-01-29'),
  mkAlbum('19', 'Kırmızı Plak', 0, 'a9', '2020-04-03'),
];

Album mkAlbum(String id, String title, int artist, String art, String date) =>
    Album(
        id: id,
        title: title,
        art: img(art),
        artists: [slim(artists[artist])],
        fans: 23120,
        library: true,
        type: AlbumType.ALBUM,
        releaseDate: date,
        favoriteDate: date);

const titles = [
  'Vapur Kalkmadan', 'Şehir Uyurken', 'İki Kıyı Arası', 'Gölgede Çay',
  'Son Sefer', 'Martılar Bilir', 'Işıklar Sönünce', 'Uzun Bir Dalganın Sesi',
  'Üşüdüm Biraz', 'Karşıya Geçerken', 'Sabahın İlk Düdüğü'
];

List<Track> tracksOf(Album a) => List.generate(
    titles.length,
    (i) => Track(
        id: '${a.id}$i',
        title: titles[i],
        album: Album(id: a.id, title: a.title, art: a.art),
        artists: a.artists!,
        albumArt: a.art,
        trackNumber: i + 1,
        diskNumber: 1,
        explicit: i == 4,
        available: i != 7,
        addedDate: 1700000000 + i,
        lyrics: LyricsFull(id: '77'),
        playbackDetails: ['a', 'b', 'c'],
        duration: Duration(seconds: 171 + i * 17)));

List<Track> mixed() => List.generate(10, (i) {
      final a = albums[i % albums.length];
      return tracksOf(a)[(i * 3) % titles.length]..offline = i.isEven;
    });

final playlists = [
  Playlist(id: '20', title: 'Yağmurlu Pazar', image: img('a8'), trackCount: 42, duration: const Duration(minutes: 161), user: User(id: '99', name: 'Elif'), tracks: mixed(), library: true, description: 'Camın kenarı, çay, hiçbir yere yetişmemek.'),
  Playlist(id: '21', title: 'Koşu 5K', image: img('a1'), trackCount: 18, duration: const Duration(minutes: 63), user: User(id: '99', name: 'Elif'), tracks: mixed(), library: true),
  Playlist(id: '22', title: 'Türkçe Alternatif', image: img('a5'), trackCount: 120, duration: const Duration(minutes: 423), user: User(id: '5', name: 'Deezer Editörü'), tracks: mixed(), library: true),
  Playlist(id: '23', title: 'Odaklan', image: img('a7'), trackCount: 64, duration: const Duration(minutes: 240), user: User(id: '5', name: 'Deezer Editörü'), tracks: mixed(), library: true),
];

HomePage home() => HomePage(sections: [
      HomePageSection(title: 'Sana özel', layout: HomePageSectionLayout.ROW, hasMore: false, items: [
        HomePageItem(type: HomePageItemType.FLOW, value: DeezerFlow(id: 'default', title: 'Flow', cover: img('a5'))),
        HomePageItem(type: HomePageItemType.FLOW, value: DeezerFlow(id: 'chill', title: 'Sakin', cover: img('a8'))),
        HomePageItem(type: HomePageItemType.FLOW, value: DeezerFlow(id: 'party', title: 'Parti', cover: img('a9'))),
      ]),
      HomePageSection(title: 'Kaldığın yerden devam et', layout: HomePageSectionLayout.ROW, hasMore: true, items: [
        for (final p in playlists) HomePageItem(type: HomePageItemType.PLAYLIST, value: p),
      ]),
      HomePageSection(title: 'Yeni çıkanlar', layout: HomePageSectionLayout.ROW, hasMore: true, items: [
        for (final a in albums) HomePageItem(type: HomePageItemType.ALBUM, value: a),
      ]),
      HomePageSection(title: 'Sevdiğin sanatçılar', layout: HomePageSectionLayout.ROW, items: [
        for (final a in artists) HomePageItem(type: HomePageItemType.ARTIST, value: a),
      ]),
    ]);

class FakeDeezer extends DeezerAPI {
  FakeDeezer() {
    arl = 'x';
    userId = '99';
    userName = 'ismail';
    favoritesPlaylistId = '1000';
  }
  @override
  Future<bool> authorize() async => true;
  @override
  Future<HomePage> homePage() async => home();
  @override
  Future<HomePage> getChannel(String target) async => home();
  @override
  Future<Album> album(String id) async {
    final a = albums.firstWhere((x) => x.id == id);
    return mkAlbum(a.id!, a.title!, 0, 'a0', a.releaseDate!)
      ..art = a.art
      ..artists = a.artists
      ..tracks = tracksOf(a);
  }
  @override
  Future<Artist> artist(String id) async => Artist(
      id: '1', name: 'Mavi Saat', picture: img('p2'), fans: 184230, albumCount: 9, radio: true, library: true,
      topTracks: tracksOf(albums[0]), albums: List.of(albums),
      highlight: ArtistHighlight(title: 'Yeni albüm', type: ArtistHighlightType.ALBUM, data: albums[0]));
  @override
  Future<Playlist> playlist(String id, {int nb = 100}) async =>
      Playlist(id: id, title: 'Favoriler', image: img('a3'), tracks: mixed(), trackCount: 10, user: User(id: '99', name: 'Elif'), duration: const Duration(minutes: 41));
  @override
  Future<Playlist> fullPlaylist(String id) => playlist(id);
  @override
  Future<List<Album>> getAlbums() async => List.of(albums);
  @override
  Future<List<Artist>> getArtists() async => List.of(artists);
  @override
  Future<List<Playlist>> getPlaylists() async => List.of(playlists);
  @override
  Future<List<Album>> discographyPage(String artistId, {int start = 0, int nb = 50}) async => [];
  @override
  Future<List<String>?> getFavoriteTrackIds() async => ['100', '101'];
  @override
  Future<SearchResults> search(String query) async => SearchResults(
      tracks: mixed(), albums: albums, artists: artists, playlists: playlists,
      shows: [Show(id: '1', name: 'Gece Yarısı Sohbetleri', description: 'Haftalık müzik podcast’i', art: img('a4'))], episodes: []);
  @override
  Future<List> searchSuggestions(String query) async => ['mavi saat', 'mavi saat gece vapuru', 'mavi'];
  @override
  Future<Lyrics> lyrics(String trackId) async {
    //Made-up filler lines
    const l = ['Vapur düdüğü üç kere', 'Şehir ağır ağır iner suya', 'Bir çay, iki şeker, uzun yol', 'Işıklar karşıda titrer', 'Ben burada, sen kıyıda', 'Gece bize yer açar', 'Martılar bilir bu saati', 'Kimse sormaz nereye'];
    return LyricsFull(id: '77', syncedLyrics: [
      for (int i = 0; i < l.length; i++)
        SynchronizedLyric(offset: Duration(seconds: 60 + i * 7), duration: const Duration(seconds: 7), text: l[i], lrcTimestamp: '')
    ]);
  }
}

class FakeDownloads extends DownloadManager {
  @override
  Future init() async {}
  @override
  Future start() async {}
  @override
  Future stop() async {}
  @override
  Future updateServiceSettings() async {}
  @override
  Future<bool> checkOffline({Album? album, Track? track, Playlist? playlist}) async =>
      track != null ? track.id.hashCode % 3 == 0 : false;
  @override
  Future<List<Track>> allOfflineTracks() async => mixed().take(4).toList();
  @override
  Future<List<Album>> getOfflineAlbums() async => albums.take(2).toList();
  @override
  Future<List<Playlist>> getOfflinePlaylists() async => [playlists[0]];
  @override
  Future<List<String>> getStats() async => ['128', '11', '3', '4.21 GB', '38.60 GB'];
  @override
  Future<List<Download>> getDownloads() async {
    Download d(int id, int t, String art, DownloadState s, {int q = 9, bool priv = false}) => Download(
        id: id, path: '/x', private: priv, trackId: '$id', md5origin: '', mediaVersion: '', title: titles[t],
        image: 'https://img.test/$art.jpg', state: s, received: 18200000 + id * 2100000, filesize: 41200000, quality: q);
    return [
      d(1, 0, 'a0', DownloadState.DOWNLOADING), d(2, 1, 'a0', DownloadState.DOWNLOADING), d(3, 2, 'a0', DownloadState.POST),
      d(4, 3, 'a0', DownloadState.NONE), d(5, 4, 'a0', DownloadState.NONE), d(6, 5, 'a0', DownloadState.NONE, q: 3),
      d(7, 6, 'a3', DownloadState.ERROR), d(8, 8, 'a5', DownloadState.DEEZER_ERROR),
      d(9, 9, 'a2', DownloadState.DONE), d(10, 10, 'a6', DownloadState.DONE, priv: true),
    ];
  }
}

class FakePlayer extends BaseAudioHandler implements AudioPlayerHandler {
  final BehaviorSubject<QueueState> _qs = BehaviorSubject();
  FakePlayer({int index = 1, bool playing = true}) {
    final q = tracksOf(albums[0]).map((t) => t.toMediaItem()).toList();
    queueSource = QueueSource(id: '10', text: 'Gece Vapuru', source: 'album');
    currentIndex = index;
    queue.add(q);
    mediaItem.add(q[index]);
    playbackState.add(PlaybackState(
        playing: playing, processingState: AudioProcessingState.ready, queueIndex: index,
        speed: 0.0, updatePosition: const Duration(seconds: 83)));
    _qs.add(QueueState(q, index, null, AudioServiceRepeatMode.all, AudioServiceShuffleMode.none));
  }
  @override
  QueueSource? queueSource;
  @override
  int currentIndex = 0;
  @override
  Stream<QueueState> get queueStateStream => _qs.stream;
  @override
  QueueState get queueState => _qs.value;
  @override
  LoopMode getLoopMode() => LoopMode.all;
  @override
  dynamic noSuchMethod(Invocation i) => i.isMethod ? Future<void>.value() : null;
}

Future<void> loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in manifest) {
    final loader = FontLoader(f['family']);
    for (final a in f['fonts']) {
      loader.addFont(rootBundle.load(a['asset']));
    }
    await loader.load();
  }
  //What Android falls back to
  final dir = io.Directory('${io.Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts');
  for (final fam in ['Roboto', '.SF UI Text', '.SF UI Display']) {
    final loader = FontLoader(fam);
    for (final w in ['Regular', 'Medium', 'Bold', 'Black', 'Light']) {
      loader.addFont(Future.value(ByteData.sublistView(io.File('${dir.path}/Roboto-$w.ttf').readAsBytesSync())));
    }
    await loader.load();
  }
}

void setupFakes(WidgetTester? tester) {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final tmp = io.Directory.systemTemp.createTempSync('rf').path;
  m.setMockMethodCallHandler(const MethodChannel('r.r.refreezer/native'), (c) async {
    if (c.method == 'getStreamInfo') return {'format': 'FLAC', 'size': 21400000, 'source': 'stream'};
    if (c.method == 'arch') return 'arm64';
    return null;
  });
  m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => tmp);
  m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), (c) async => ['wifi']);
  m.setMockMethodCallHandler(const MethodChannel('PonnamKarthik/fluttertoast'), (c) async => true);
  m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/package_info'),
      (c) async => {'appName': 'ReFreezer', 'packageName': 'r.r.refreezer', 'version': '0.7.15', 'buildNumber': '1'});
  CachedNetworkImageProvider.defaultCacheManager = FakeCacheManager();
  settings = Settings.fromJson({})..downloadPath = '/storage/emulated/0/Music';
  settings.language = 'tr_TR';
  cache = Cache.fromJson({})..libraryTracks = ['100', '101'];
  cache.history = mixed();
  cache.searchHistory = [
    SearchHistoryItem(artists[0], SearchHistoryItemType.ARTIST),
    SearchHistoryItem(albums[1], SearchHistoryItemType.ALBUM),
    SearchHistoryItem(playlists[2], SearchHistoryItemType.PLAYLIST),
    SearchHistoryItem(mixed()[3], SearchHistoryItemType.TRACK),
  ];
  deezerAPI = FakeDeezer();
  downloadManager = FakeDownloads()..running = true;
  if (GetIt.I.isRegistered<AudioPlayerHandler>()) GetIt.I.unregister<AudioPlayerHandler>();
  GetIt.I.registerSingleton<AudioPlayerHandler>(FakePlayer());
}
