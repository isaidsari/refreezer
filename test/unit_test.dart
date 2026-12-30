import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:refreezer/api/lastfm.dart';
import 'package:refreezer/settings.dart';
import 'package:refreezer/ui/login_screen.dart';
import 'package:refreezer/utils/file_utils.dart';

String _md5(String s) => md5.convert(utf8.encode(s)).toString();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('file sizes are readable', () {
    expect(filesize(0), '0 B');
    expect(filesize(1536), '1.50 KB');
    expect(filesize(41200000), '39.29 MB');
    expect(filesize(null), '0 B');
  });

  test('LastFM login and scrobble are signed', () async {
    final requests = <http.Request>[];
    final client = MockClient((r) async {
      requests.add(r);
      return http.Response(
          r.method == 'GET'
              ? '{"session":{"name":"u","key":"SESSION"}}'
              : '{"scrobbles":{}}',
          200);
    });
    final hash = LastFM.hashPassword('secret');
    expect(hash, _md5('secret'));
    final last = await LastFM.authenticate(
        apiKey: 'K', apiSecret: 'S', username: 'u', passwordHash: hash, client: client);
    final q = requests[0].url.queryParameters;
    final token = _md5('u$hash');
    expect(q['authToken'], token);
    expect(q['api_sig'], _md5('api_keyKauthToken${token}methodauth.getMobileSessionusernameuS'));

    await last.scrobble(
        track: 'Şarkı', artist: 'Ağaç', album: null, timestamp: DateTime.fromMillisecondsSinceEpoch(5000));
    final b = requests[1].bodyFields;
    expect(b['sk'], 'SESSION');
    expect(b.containsKey('album'), false);
    expect(b['api_sig'],
        _md5('api_keyKartistAğaçchosenByUser0methodtrack.scrobbleskSESSIONtimestamp5trackŞarkıS'));
  });

  test('LastFM errors are thrown', () {
    final client = MockClient((_) async => http.Response('{"error":4,"message":"Authentication Failed"}', 403));
    expect(
        LastFM.authenticate(apiKey: 'K', apiSecret: 'S', username: 'u', passwordHash: 'x', client: client),
        throwsA(isA<LastFMException>()));
  });

  test('ARL is read from the app link', () {
    final link = Uri.encodeComponent('https://www.deezer.com/open?arl=abc123&x=1');
    expect(arlFromAppLink('intent://deezer.page.link/?link=$link&apn=deezer.android.app#Intent;scheme=https;end'), 'abc123');
    expect(arlFromAppLink('intent://dzr.page.link/?link=$link#Intent;end'), 'abc123');
    expect(arlFromAppLink('https://www.deezer.com/login'), null);
    expect(arlFromAppLink('intent://deezer.page.link/?x=1'), null);
  });

  // settings.json as written by version 0.7.15
  const old = '''{"language":"tr_TR","ignoreInterruptions":true,"enableEqualizer":false,"arl":"abc","wifiQuality":"FLAC",
    "mobileQuality":"MP3_128","offlineQuality":"FLAC","downloadQuality":"ASK","downloadPath":"/storage/emulated/0/Music",
    "downloadFilename":"%0trackNumber% %title%","albumFolder":true,"artistFolder":false,"albumDiscFolder":true,"overwriteDownload":true,
    "downloadThreads":5,"playlistFolder":true,"downloadLyrics":false,"trackCover":true,"albumCover":false,"nomediaFiles":true,
    "artistSeparator":"; ","singletonFilename":"%title%","albumArtResolution":1000,"tags":["title","artist"],"theme":"Black",
    "useSystemTheme":true,"colorGradientBackground":false,"blurPlayerBackground":true,"font":"Deezer","lyricsVisualizer":false,
    "displayMode":1,"primaryColor":4290646630,"useArtColor":false,"appIcon":"CatIcon","deezerLanguage":"tr","deezerCountry":"TR",
    "logListen":true,"proxyAddress":null,"lastFMUsername":"u","lastFMPassword":"h","spotifyClientId":null,"spotifyClientSecret":null,"spotifyCredentials":null}''';

  test('settings of the previous version survive', () {
    final Map<String, dynamic> before = jsonDecode(old);
    final after = jsonDecode(jsonEncode(Settings.fromJson(jsonDecode(old)).toJson()));
    //Replaced by coverColors, which is on by default
    expect(before.remove('useArtColor'), false);
    expect(after['coverColors'], true);
    for (final k in before.keys) {
      expect(after[k], before[k], reason: k);
    }
  });
}
