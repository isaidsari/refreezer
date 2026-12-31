import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:refreezer/api/cache.dart';
import 'package:refreezer/api/deezer.dart';
import 'package:refreezer/api/definitions.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/ui/login_screen.dart';
import 'package:refreezer/ui/updater.dart';
import 'package:refreezer/utils/json_file.dart';

void main() {
  group('JsonFile', () {
    late Directory dir;
    late String path;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('json_file');
      path = '${dir.path}/settings.json';
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('many saves at once leave the newest one, complete', () async {
      final saves = <Future>[];
      for (int i = 0; i < 200; i++) {
        saves.add(JsonFile.write(path, {'n': i, 'pad': 'x' * (5000 - i * 20)}));
        if (i % 50 == 0) await Future.delayed(const Duration(milliseconds: 2));
      }
      await Future.wait(saves);
      expect((await JsonFile.read(path))!['n'], 199);
      expect(dir.listSync().length, 1);
      //And it can be written again afterwards
      await JsonFile.write(path, {'n': 200});
      expect((await JsonFile.read(path))!['n'], 200);
    });

    test('there is a complete file at every moment of a save', () async {
      await JsonFile.write(path, {'n': 0});
      bool done = false;
      final writer = () async {
        for (int i = 1; i < 60; i++) {
          await JsonFile.write(path, {'n': i, 'pad': 'x' * 200000});
        }
        done = true;
      }();
      int reads = 0;
      while (!done) {
        expect(() => jsonDecode(File(path).readAsStringSync()), returnsNormally);
        reads++;
        await Future.delayed(Duration.zero);
      }
      await writer;
      expect(reads, greaterThan(20));
    });

    test('a broken file does not stop the app', () async {
      for (final broken in ['', '{"arl":"abc","down', '[1]']) {
        File(path).writeAsStringSync(broken);
        expect(await JsonFile.read(path), null);
        expect(File(path).existsSync(), false);
        expect(File('$path.broken').readAsStringSync(), broken);
      }
      expect(await JsonFile.read('${dir.path}/none.json'), null);
    });
  });

  group('Start with damaged files', () {
    late Directory dir;
    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      dir = Directory.systemTemp.createTempSync('start');
      final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (c) async => dir.path);
      m.setMockMethodCallHandler(const MethodChannel('r.r.refreezer/system'), (c) async => '/music');
      m.setMockMethodCallHandler(const MethodChannel('r.r.refreezer/native'), (c) async => null);
    });
    tearDown(() async {
      await Future.delayed(const Duration(milliseconds: 50));
      dir.deleteSync(recursive: true);
    });

    test('settings cut off in the middle', () async {
      for (final broken in ['', '{"arl":"abc","downloadThr']) {
        File('${dir.path}/settings.json').writeAsStringSync(broken);
        final s = await Settings().loadSettings();
        expect(s.downloadPath, '/music');
        expect(s.arl, null);
        await Future.delayed(const Duration(milliseconds: 50));
      }
    });

    test('settings with a value this version does not know keep the login', () async {
      File('${dir.path}/settings.json').writeAsStringSync('{"arl":"abc","wifiQuality":"NEW_QUALITY"}');
      final s = await Settings().loadSettings();
      expect(s.arl, 'abc');
      expect(s.wifiQuality, AudioQuality.MP3_320);
    });

    test('good settings load as they are and stay the same after a save', () async {
      settings = Settings.fromJson({'arl': 'abc', 'downloadThreads': 4, 'mobileQuality': 'MP3_128'});
      await settings.save();
      final s = await Settings().loadSettings();
      expect(jsonEncode(s.toJson()), jsonEncode(settings.toJson()));
    });

    test('cache cut off in the middle', () async {
      File('${dir.path}/metacache.json').writeAsStringSync('{"history":[{"id":"1"');
      final c = await Cache.load();
      expect(c.history, isEmpty);
      c.threadsWarning = true;
      await c.save();
      expect((await Cache.load()).threadsWarning, true);
    });
  });

  group('Share links', () {
    http.Client redirecting(Map<String, String> to) => MockClient((request) async {
          expect(request.method, 'HEAD');
          final target = to[request.url.toString()];
          return target == null
              ? http.Response('', 404)
              : http.Response('', 302, headers: {'location': target});
        });

    test('new and old short links lead to the page', () async {
      final client = redirecting({
        'https://link.deezer.com/s/319Mr': 'https://www.deezer.com/track/3135556?utm=x',
        'https://dzr.page.link/abc': 'https://deezer.page.link/def',
        'https://deezer.page.link/def': 'https://www.deezer.com/en/album/302127',
        'https://link.deezer.com/s/param': 'https://link.deezer.com/open?dest=https%3A%2F%2Fwww.deezer.com%2Fplaylist%2F5',
      });
      Future<String?> resolve(String url) async =>
          (await DeezerAPI.resolveShareLink(Uri.parse(url), client))?.path;
      expect(await resolve('https://link.deezer.com/s/319Mr'), '/track/3135556');
      expect(await resolve('https://dzr.page.link/abc'), '/en/album/302127');
      expect(await resolve('https://link.deezer.com/s/param'), '/playlist/5');
      expect(await resolve('https://link.deezer.com/s/gone'), null);
    });

    test('links to somewhere else are not followed', () async {
      final client = redirecting({
        'https://link.deezer.com/s/a': 'https://example.com/track/1',
        'https://link.deezer.com/s/loop': 'https://link.deezer.com/s/loop',
      });
      expect(await DeezerAPI.resolveShareLink(Uri.parse('https://link.deezer.com/s/a'), client), null);
      expect(await DeezerAPI.resolveShareLink(Uri.parse('https://link.deezer.com/s/loop'), client), null);
    });

    test('a page address opens the page', () async {
      final link = await DeezerAPI().parseLink('https://www.deezer.com/tr/album/302127');
      expect(link!.type, DeezerLinkType.ALBUM);
      expect(link.id, '302127');
    });
  });

  test('ARL from the login cookies', () {
    final arl = 'a1' * 96;
    expect(arlFromCookies('sid=fr123; arl=$arl; dzr_uniq_id=x'), arl);
    expect(arlFromCookies('arl=$arl'), arl);
    expect(arlFromCookies('sid=fr123; arl='), null);
    expect(arlFromCookies('notarl=$arl'), null);
    expect(arlFromCookies(''), null);
    expect(arlFromCookies(null), null);
  });

  test('ARL from the app link, with the old and the new host', () {
    final link = Uri.encodeComponent('https://www.deezer.com/?arl=abc123&x=1');
    expect(arlFromAppLink('intent://deezer.page.link/?link=$link#Intent;end'), 'abc123');
    expect(arlFromAppLink('intent://link.deezer.com/?dest=$link#Intent;end'), 'abc123');
    expect(arlFromAppLink('intent://link.deezer.com/?arl=abc123#Intent;end'), 'abc123');
    expect(arlFromAppLink('intent://example.com/?link=$link#Intent;end'), null);
  });

  group('Update check', () {
    test('asks the repository this build comes from', () async {
      late Uri asked;
      final latest = await ReFreezerLatest.fetch(client: MockClient((request) async {
        asked = request.url;
        return http.Response(jsonEncode({
          'tag_name': 'v0.9.1',
          'body': null,
          'assets': [
            {'name': 'app-arm64-v8a-release.apk', 'browser_download_url': 'https://example.com/a.apk'},
            {'name': 'notes.txt', 'browser_download_url': 'https://example.com/n.txt'},
          ]
        }), 200);
      }));
      expect(asked.toString(), 'https://api.github.com/repos/isaidsari/refreezer/releases/latest');
      expect(latest.version.toString(), '0.9.1');
      expect(latest.downloads.single.abi, 'arm64-v8a');
    });

    test('no release yet means up to date, not an error', () async {
      final latest = await ReFreezerLatest.fetch(client: MockClient((_) async => http.Response('{}', 404)));
      expect(latest.version.toString(), '0.0.0');
    });

    test('other answers are errors', () async {
      expect(ReFreezerLatest.fetch(client: MockClient((_) async => http.Response('{}', 500))), throwsException);
    });
  });
}
