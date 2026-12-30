import 'dart:io' as io;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:i18n_extension/i18n_extension.dart';
import 'package:refreezer/main.dart' as app;
import 'package:refreezer/api/definitions.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/translations.i18n.dart';
import 'package:refreezer/ui/details_screens.dart';
import 'package:refreezer/ui/downloads_screen.dart';
import 'package:refreezer/ui/home_screen.dart';
import 'package:refreezer/ui/library.dart';
import 'package:refreezer/ui/login_screen.dart';
import 'package:refreezer/ui/lyrics.dart';
import 'package:refreezer/ui/menu.dart';
import 'package:refreezer/ui/player_bar.dart';
import 'package:refreezer/ui/player_screen.dart';
import 'package:refreezer/ui/search.dart';
import 'package:refreezer/ui/settings_screen.dart';

import 'fakes.dart';

/// Renders every screen with made-up data and writes it to build/shots.
/// Run with FLUTTER_ROOT set, for the Roboto files.
final out = io.Platform.environment['SHOTS'] ?? 'build/shots';

/// Same frame as MainScreen: page, mini player, navigation bar
class Shell extends StatelessWidget {
  final Widget child;
  final int index;
  const Shell(this.child, this.index, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
      body: child,
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        const PlayerBar(),
        BottomNavigationBar(
            backgroundColor: Theme.of(context).bottomAppBarTheme.color,
            currentIndex: index,
            selectedItemColor: Theme.of(context).primaryColor,
            items: [
              BottomNavigationBarItem(icon: const Icon(Icons.home), label: 'Home'.i18n),
              BottomNavigationBarItem(icon: const Icon(Icons.search), label: 'Search'.i18n),
              BottomNavigationBarItem(icon: const Icon(Icons.library_music), label: 'Library'.i18n),
            ])
      ]));
}

void main() {
  setUpAll(loadFonts);

  void shot(String name, Widget Function() w, {Future<void> Function(WidgetTester t)? act, Themes theme = Themes.Dark}) {
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      tester.view.padding = const FakeViewPadding(top: 80, bottom: 48);
      tester.view.viewPadding = const FakeViewPadding(top: 80, bottom: 48);
      setupFakes(tester);
      settings.theme = theme;
      app.updateTheme = () {};
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
          key: key,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: settings.themeData,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: supportedLocales,
              home: I18n(initialLocale: const Locale('tr', 'TR'), child: w()))));
      Future<void> settle() async {
        for (int i = 0; i < 14; i++) {
          await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 90)));
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await settle();
      if (act != null) {
        await act(tester);
        await settle();
      }
      await tester.runAsync(() async {
        final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
        final im = await b.toImage(pixelRatio: 2.0);
        final d = await im.toByteData(format: ui.ImageByteFormat.png);
        io.Directory(out).createSync(recursive: true);
        io.File('$out/$name.png').writeAsBytesSync(d!.buffer.asUint8List());
      });
      final errors = <Object>[];
      Object? e;
      while ((e = tester.takeException()) != null) {
        errors.add(e!);
      }
      if (errors.isNotEmpty) print('$name: $errors');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      debugDisableShadows = true;
    });
  }

  shot('01_home', () => const Shell(HomeScreen(), 0));
  shot('02_search', () => const Shell(SearchScreen(), 1));
  shot('03_results', () => const Shell(SearchResultsScreen('mavi'), 1));
  shot('04_library', () => const Shell(LibraryScreen(), 2));
  shot('05_tracks', () => const Shell(LibraryTracks(), 2));
  shot('06_albums', () => const Shell(LibraryAlbums(), 2));
  shot('07_playlists', () => const Shell(LibraryPlaylists(), 2));
  shot('08_album', () => Shell(AlbumDetails(albums[0]..tracks = []), 2));
  shot('09_artist', () => Shell(ArtistDetails(Artist(id: '1', name: 'Mavi Saat')), 2));
  shot('10_playlist', () => Shell(PlaylistDetails(playlists[0]), 2));
  shot('11_player', () => const PlayerScreen());
  shot('12_queue', () => const QueueScreen());
  shot('13_lyrics', () => const LyricsScreen(trackId: '101'));
  shot('14_downloads', () => const DownloadsScreen());
  shot('15_settings', () => const SettingsScreen());
  shot('16_appearance', () => const AppearanceSettings());
  shot('17_download_settings', () => const DownloadsSettings());
  shot('18_login', () => LoginWidget(callback: () {}));
  shot('19_menu', () => const Shell(LibraryTracks(), 2), act: (t) async {
    final c = t.element(find.byType(LibraryTracks));
    MenuSheet().defaultTrackMenu(tracksOf(albums[0])[1], context: c);
  });
  shot('20_home_light', () => const Shell(HomeScreen(), 0), theme: Themes.Light);
}
