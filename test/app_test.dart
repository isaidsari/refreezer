import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:refreezer/api/deezer.dart';
import 'package:refreezer/main.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/ui/details_screens.dart';
import 'package:refreezer/ui/home_screen.dart';
import 'package:refreezer/ui/library.dart';
import 'package:refreezer/ui/player_screen.dart';
import 'package:refreezer/ui/restartable.dart';
import 'package:refreezer/ui/search.dart';
import 'package:refreezer/ui/settings_screen.dart';

import 'fakes.dart';

/// The whole app, from the first frame
void main() {
  setUpAll(loadFonts);

  Future<void> settle(WidgetTester t) async {
    for (int i = 0; i < 8; i++) {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 250));
    }
  }

  testWidgets('tabs, pages and the back button', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    setupFakes(t);
    settings
      ..arl = 'x'
      ..language = 'en_US';
    final left = <String>[];
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'com.llfbandit.app_links/messages',
      'com.llfbandit.app_links/events',
      'plugins.flutter.io/quick_actions',
    ]) {
      m.setMockMethodCallHandler(MethodChannel(name), (c) async => null);
    }
    m.setMockMethodCallHandler(const MethodChannel('r.r.refreezer/system'), (
      c,
    ) async {
      left.add(c.method);
      return null;
    });

    await t.pumpWidget(const Restartable(child: ReFreezerApp()));
    await settle(t);
    expect(find.byType(HomeScreen), findsOneWidget);

    Future<void> back() async {
      await t.binding.handlePopRoute();
      await settle(t);
    }

    Future<void> tap(Finder f) async {
      await t.tap(f);
      await settle(t);
    }

    //Album over the first tab, back to it
    await tap(find.text('Turuncu Oda').first);
    expect(find.byType(AlbumDetails), findsOneWidget);
    await back();
    expect(find.byType(AlbumDetails), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    //A menu closes before anything else
    await t.longPress(find.text('Turuncu Oda').first);
    await settle(t);
    expect(find.text('Share'), findsOneWidget);
    await back();
    expect(find.text('Share'), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    //So does the player
    await tap(find.text('Şehir Uyurken').last);
    expect(find.byType(PlayerScreen), findsOneWidget);
    await back();
    expect(find.byType(PlayerScreen), findsNothing);

    await tap(find.text('Search').last);
    expect(find.byType(SearchScreen), findsOneWidget);
    await tap(find.text('Library').last);
    expect(find.byType(LibraryScreen), findsOneWidget);

    //A tab closes what is open over it
    await tap(find.byIcon(Icons.settings_rounded));
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tap(find.text('Home').last);
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);

    //Nothing left to close: the app goes to the background
    left.clear();
    await back();
    expect(left, ['moveToBack']);
    expect(find.byType(HomeScreen), findsOneWidget);

    expect(deezerAPI, isA<FakeDeezer>());
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  });
}
