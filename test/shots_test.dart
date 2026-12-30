import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:i18n_extension/i18n_extension.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refreezer/api/definitions.dart';
import 'package:refreezer/main.dart' as app;
import 'package:refreezer/service/audio_service.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/translations.i18n.dart';
import 'package:refreezer/ui/details_screens.dart';
import 'package:refreezer/ui/downloads_screen.dart';
import 'package:refreezer/ui/error.dart';
import 'package:refreezer/ui/home_screen.dart';
import 'package:refreezer/ui/importer_screen.dart';
import 'package:refreezer/ui/library.dart';
import 'package:refreezer/ui/login_screen.dart';
import 'package:refreezer/ui/lyrics.dart';
import 'package:refreezer/ui/menu.dart';
import 'package:refreezer/ui/navigation_bar.dart';
import 'package:refreezer/ui/player_screen.dart';
import 'package:refreezer/ui/search.dart';
import 'package:refreezer/ui/settings_screen.dart';
import 'package:refreezer/ui/theme/app_theme.dart';
import 'package:refreezer/ui/theme/cover_theme.dart';

import 'fakes.dart';

/// Renders every screen with made-up data and writes it to build/shots.
/// Run with FLUTTER_ROOT set, for the Roboto files.
/// A screen that overflows or throws fails its test.
final out = io.Platform.environment['SHOTS'] ?? 'build/shots';

/// Same frame as MainScreen: page, mini player, tabs
class Shell extends StatelessWidget {
  final Widget child;
  final int index;

  /// A page that was opened from a tab, with a way back
  final bool pushed;
  const Shell(this.child, this.index, {super.key, this.pushed = false});

  @override
  Widget build(BuildContext context) => Scaffold(
    extendBody: true,
    resizeToAvoidBottomInset: false,
    body: Navigator(
      onGenerateInitialRoutes: (_, _) => [
        if (pushed) MaterialPageRoute(builder: (_) => const Scaffold()),
        MaterialPageRoute(builder: (_) => child),
      ],
    ),
    bottomNavigationBar: MainNavigationBar(selected: index, onSelected: (_) {}),
  );
}

const portrait = Size(1080, 2340);
const landscape = Size(2340, 1080);

void main() {
  setUpAll(loadFonts);

  void shot(
    String name,
    Widget Function() w, {
    Future<void> Function(WidgetTester t)? act,
    void Function()? setup,
    Themes theme = Themes.Dark,
    Size size = portrait,
    double textScale = 1,
    Locale locale = const Locale('tr', 'TR'),
  }) {
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 2.75;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      final bars = size == portrait
          ? const FakeViewPadding(top: 80, bottom: 48)
          : const FakeViewPadding(top: 66, bottom: 48, left: 80);
      tester.view.padding = bars;
      tester.view.viewPadding = bars;
      setupFakes(tester);
      settings.theme = theme;
      setup?.call();
      playingCover.reset();
      playingCover.follow(GetIt.I<AudioPlayerHandler>().mediaItem);
      final key = GlobalKey();
      final changed = ValueNotifier(0);
      app.updateTheme = () => changed.value++;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ListenableBuilder(
            listenable: Listenable.merge([playingCover, changed]),
            builder: (context, _) => MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(
                settings,
                appScheme(settings, playingCover.value),
              ),
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: supportedLocales,
              home: I18n(initialLocale: locale, child: w()),
            ),
          ),
        ),
      );
      Future<void> settle() async {
        for (int i = 0; i < 14; i++) {
          await tester.runAsync(
            () => Future.delayed(const Duration(milliseconds: 40)),
          );
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await settle();
      if (act != null) {
        await act(tester);
        await settle();
      }
      await tester.runAsync(() async {
        final b =
            key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final im = await b.toImage(pixelRatio: 2.0);
        final d = await im.toByteData(format: ui.ImageByteFormat.png);
        io.Directory(out).createSync(recursive: true);
        io.File('$out/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      debugDisableShadows = true;
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
  }

  Future<void> scroll(WidgetTester t, double by) async {
    await t.drag(
      find.byType(Scrollable).last,
      Offset(0, -by),
      warnIfMissed: false,
    );
  }

  Widget album() =>
      Shell(AlbumDetails(albums[0]..tracks = []), 2, pushed: true);
  Widget artist() => Shell(
    ArtistDetails(
      Artist(id: '1', name: 'Mavi Saat', picture: artists[0].picture),
    ),
    2,
    pushed: true,
  );
  Widget playlist() => Shell(PlaylistDetails(playlists[0]), 2, pushed: true);
  Widget page(Widget w, [int tab = 2]) => Shell(w, tab, pushed: true);

  shot('01_home', () => const Shell(HomeScreen(), 0));
  shot('02_search', () => const Shell(SearchScreen(), 1));
  shot(
    '02b_suggestions',
    () => const Shell(SearchScreen(), 1),
    act: (t) => t.enterText(find.byType(TextField), 'mavi'),
  );
  shot('03_results', () => page(const SearchResultsScreen('mavi'), 1));
  shot('04_library', () => const Shell(LibraryScreen(), 2));
  shot('05_tracks', () => page(const LibraryTracks()));
  shot('06_albums', () => page(const LibraryAlbums()));
  shot('06b_artists', () => page(const LibraryArtists()));
  shot('07_playlists', () => page(const LibraryPlaylists()));
  shot('08_album', album);
  shot('08b_album_scrolled', album, act: (t) => scroll(t, 420));
  shot('09_artist', artist);
  shot('09b_artist_scrolled', artist, act: (t) => scroll(t, 700));
  shot('10_playlist', playlist);
  shot('11_player', () => const PlayerScreen());
  shot('12_queue', () => const QueueScreen());
  shot('13_lyrics', () => const LyricsScreen(trackId: '101'));
  shot('14_downloads', () => page(const DownloadsScreen()));
  shot('15_settings', () => page(const SettingsScreen()));
  shot('16_appearance', () => page(const AppearanceSettings()));
  shot('17_download_settings', () => page(const DownloadsSettings()));
  shot('17b_quality', () => page(const QualitySettings()));
  shot('17c_general', () => page(const GeneralSettings()));
  shot('17d_deezer', () => page(const DeezerSettings()));
  shot('17e_about', () => page(const CreditsScreen()));
  shot('17f_tags', () => page(const TagSelectionScreen()));
  shot(
    '18_login',
    () => LoginWidget(callback: () {}),
    // Deezer can't be reached from a test, so it says that it's unavailable
    act: (t) => t.tap(find.text('Devam et')),
  );
  shot(
    '18b_token',
    () => LoginWidget(callback: () {}),
    act: (t) async {
      await t.tap(find.text('Devam et'));
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.byIcon(Icons.key_rounded));
    },
  );
  shot(
    '19_menu',
    () => page(const LibraryTracks()),
    act: (t) async {
      final c = t.element(find.byType(LibraryTracks));
      MenuSheet().defaultTrackMenu(tracksOf(albums[0])[1], context: c);
    },
  );
  shot(
    '19b_menu_playlist',
    () => page(const LibraryPlaylists()),
    act: (t) async {
      final c = t.element(find.byType(LibraryPlaylists));
      MenuSheet().defaultPlaylistMenu(playlists[1], context: c);
    },
  );
  shot(
    '19c_sleep',
    () => const PlayerScreen(),
    act: (t) async {
      showDialog(
        context: t.element(find.byType(PlayerScreen)),
        builder: (_) => const SleepTimerDialog(),
      );
    },
  );
  shot(
    '19d_new_playlist',
    () => page(const LibraryPlaylists()),
    act: (t) async {
      showDialog(
        context: t.element(find.byType(LibraryPlaylists)),
        builder: (_) => const CreatePlaylistDialog(),
      );
    },
  );
  shot(
    '19e_select_playlist',
    () => page(const LibraryPlaylists()),
    act: (t) async {
      showDialog(
        context: t.element(find.byType(LibraryPlaylists)),
        builder: (_) => SelectPlaylistDialog(callback: () {}),
      );
    },
  );
  shot(
    '19f_theme',
    () => page(const AppearanceSettings()),
    act: (t) => t.tap(find.text('Tema')),
  );
  shot('21_history', () => page(const HistoryScreen()));
  shot('22_import', () => page(const SpotifyImporterV2()));
  shot('23_error', () => page(const Scaffold(body: ErrorScreen())));

  // The same in other clothes
  for (final (n, theme) in [
    ('light', Themes.Light),
    ('black', Themes.Black),
    ('deezer', Themes.Deezer),
  ]) {
    shot('30_${n}_home', () => const Shell(HomeScreen(), 0), theme: theme);
    shot('31_${n}_album', album, theme: theme);
    shot('32_${n}_player', () => const PlayerScreen(), theme: theme);
    shot(
      '33_${n}_library',
      () => const Shell(LibraryScreen(), 2),
      theme: theme,
    );
    shot(
      '34_${n}_lyrics',
      () => const LyricsScreen(trackId: '101'),
      theme: theme,
    );
    shot(
      '35_${n}_settings',
      () => page(const AppearanceSettings()),
      theme: theme,
    );
    shot(
      '36_${n}_menu',
      () => page(const LibraryTracks()),
      theme: theme,
      act: (t) async {
        final c = t.element(find.byType(LibraryTracks));
        MenuSheet().defaultTrackMenu(tracksOf(albums[1])[1], context: c);
      },
    );
  }

  shot('40_wide_home', () => const Shell(HomeScreen(), 0), size: landscape);
  shot('41_wide_album', album, size: landscape);
  shot('42_wide_player', () => const PlayerScreen(), size: landscape);
  shot(
    '43_wide_lyrics',
    () => const LyricsScreen(trackId: '101'),
    size: landscape,
  );
  shot(
    '44_wide_library',
    () => const Shell(LibraryScreen(), 2),
    size: landscape,
  );
  shot(
    '45_wide_settings',
    () => page(const AppearanceSettings()),
    size: landscape,
  );
  shot(
    '46_wide_menu',
    () => page(const LibraryTracks()),
    size: landscape,
    act: (t) async {
      final c = t.element(find.byType(LibraryTracks));
      MenuSheet().defaultTrackMenu(tracksOf(albums[0])[1], context: c);
    },
  );

  // Colors of the covers turned off
  void plain() => settings
    ..coverColors = false
    ..blurPlayerBackground = false
    ..primaryColor = const Color(0xffeca704);
  shot('50_plain_home', () => const Shell(HomeScreen(), 0), setup: plain);
  shot('51_plain_album', album, setup: plain);
  shot('52_plain_player', () => const PlayerScreen(), setup: plain);

  // Big text
  shot('60_big_home', () => const Shell(HomeScreen(), 0), textScale: 1.5);
  shot('61_big_player', () => const PlayerScreen(), textScale: 1.5);
  shot('62_big_album', album, textScale: 1.5);
  shot('63_big_library', () => const Shell(LibraryScreen(), 2), textScale: 1.5);
  shot('64_big_albums', () => page(const LibraryAlbums()), textScale: 1.5);
  shot('65_big_search', () => const Shell(SearchScreen(), 1), textScale: 1.5);

  // Long words
  const german = Locale('de', 'DE');
  shot('70_de_library', () => const Shell(LibraryScreen(), 2), locale: german);
  shot('71_de_album', album, locale: german);
  shot('72_de_player', () => const PlayerScreen(), locale: german);
  shot(
    '73_de_downloads',
    () => page(const DownloadsSettings()),
    locale: german,
  );
}
