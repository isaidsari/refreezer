import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:i18n_extension/i18n_extension.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refreezer/api/cache.dart';
import 'package:refreezer/main.dart' as app;
import 'package:refreezer/service/audio_service.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/translations.i18n.dart';
import 'package:refreezer/ui/details_screens.dart';
import 'package:refreezer/ui/library.dart';
import 'package:refreezer/ui/lyrics.dart';
import 'package:refreezer/ui/navigation_bar.dart';
import 'package:refreezer/ui/player_screen.dart';
import 'package:refreezer/ui/search.dart';
import 'package:refreezer/ui/settings_screen.dart';
import 'package:refreezer/ui/theme/app_theme.dart';
import 'package:refreezer/ui/theme/cover_theme.dart';
import 'package:refreezer/utils/navigator_keys.dart';

import 'fakes.dart';

/// Taps through the screens with made-up data
void main() {
  setUpAll(loadFonts);

  Future<void> settle(WidgetTester t) async {
    for (int i = 0; i < 8; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  /// The page inside of the frame of the app, with its two navigators
  Future<void> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    setupFakes(t);
    playingCover.reset();
    playingCover.follow(GetIt.I<AudioPlayerHandler>().mediaItem);
    final changed = ValueNotifier(0);
    app.updateTheme = () => changed.value++;
    await t.pumpWidget(
      ListenableBuilder(
        listenable: Listenable.merge([changed, playingCover]),
        builder: (context, _) => MaterialApp(
          theme: buildTheme(settings, appScheme(settings, playingCover.value)),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: supportedLocales,
          home: I18n(
            initialLocale: const Locale('en', 'US'),
            child: Scaffold(
              extendBody: true,
              bottomNavigationBar: MainNavigationBar(
                selected: 2,
                onSelected: (_) {},
              ),
              body: Navigator(
                key: customNavigatorKey,
                onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => page),
              ),
            ),
          ),
        ),
      ),
    );
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(f);
    await settle(t);
  }

  testWidgets('menu of a track closes and leaves the page', (t) async {
    await open(t, const LibraryTracks());
    await t.longPress(find.text('Şehir Uyurken').first);
    await settle(t);
    expect(find.text('Add to queue'), findsOneWidget);
    await tap(t, find.text('Add to queue'));
    expect(find.text('Add to queue'), findsNothing);
    expect(find.byType(LibraryTracks), findsOneWidget);
    await close(t);
  });

  testWidgets('from the mini player to the album', (t) async {
    await open(t, const LibraryScreen());
    await tap(t, find.text('Şehir Uyurken'));
    expect(find.byType(PlayerScreen), findsOneWidget);
    await tap(t, find.byIcon(Icons.more_horiz_rounded));
    await tap(t, find.text('Go to Gece Vapuru'));
    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(AlbumDetails), findsOneWidget);
    await close(t);
  });

  testWidgets('artist from the player', (t) async {
    await open(t, const LibraryScreen());
    await tap(t, find.text('Şehir Uyurken'));
    await tap(t, find.text('Mavi Saat').last);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(find.byType(ArtistDetails), findsOneWidget);
    await close(t);
  });

  testWidgets('player goes away by dragging it down', (t) async {
    await open(t, const LibraryScreen());
    await tap(t, find.text('Şehir Uyurken'));
    await t.drag(find.byType(PlayerScreen), const Offset(0, 500));
    await settle(t);
    expect(find.byType(PlayerScreen), findsNothing);
    await close(t);
  });

  testWidgets('lyrics and queue open from the player', (t) async {
    await open(t, const LibraryScreen());
    await tap(t, find.text('Şehir Uyurken'));
    await tap(t, find.byType(LyricsIconButton));
    expect(find.byType(LyricsScreen), findsOneWidget);
    await tap(t, find.byIcon(Icons.keyboard_arrow_down_rounded).last);
    expect(find.byType(LyricsScreen), findsNothing);
    await tap(t, find.byIcon(Icons.queue_music_rounded));
    expect(find.byType(QueueScreen), findsOneWidget);
    await close(t);
  });

  testWidgets('theme and cover colors', (t) async {
    await open(t, const AppearanceSettings());
    Color primary() =>
        Theme.of(t.element(find.byType(AppearanceSettings)))
            .colorScheme
            .primary;
    final fromCover = primary();
    await tap(t, find.text('Use album art primary color'));
    expect(settings.coverColors, false);
    expect(primary(), isNot(fromCover));
    await tap(t, find.text('Theme'));
    await tap(t, find.text('Black (AMOLED)'));
    expect(settings.theme, Themes.Black);
    expect(
      Theme.of(t.element(find.byType(AppearanceSettings))).colorScheme.surface,
      Colors.black,
    );
    await close(t);
  });

  testWidgets('search history can be cleared', (t) async {
    await open(t, const SearchScreen());
    expect(find.text('Turuncu Oda'), findsOneWidget);
    await tap(t, find.text('Clear'));
    expect(find.text('Turuncu Oda'), findsNothing);
    expect(cache.searchHistory, isEmpty);
    await close(t);
  });

  testWidgets('sorting of the library is kept', (t) async {
    await open(t, const LibraryArtists());
    await tap(t, find.byIcon(Icons.sort_rounded));
    await tap(t, find.text('Alphabetic'));
    final names = t
        .widgetList<Text>(find.byType(Text))
        .map((w) => w.data)
        .where((s) => artists.any((a) => a.name == s))
        .toList();
    expect(names.first, 'Ağaç Ev');
    expect(cache.sorts.any((s) => s.type.name == 'ALPHABETIC'), true);
    await close(t);
  });

  testWidgets('quality is saved', (t) async {
    await open(t, const QualitySettings());
    await tap(t, find.text('FLAC').first);
    expect(settings.mobileQuality, AudioQuality.FLAC);
    await close(t);
  });

  testWidgets('playlist picker shows the playlists', (t) async {
    await open(t, const LibraryTracks());
    await t.longPress(find.text('Şehir Uyurken').first);
    await settle(t);
    await tap(t, find.text('Add to playlist'));
    expect(find.text('Koşu 5K'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    await close(t);
  });
}
