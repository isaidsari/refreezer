import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// The two Last.fm calls the app needs: login and scrobble.
/// https://www.last.fm/api/authspec
class LastFM {
  static final Uri _endpoint = Uri.parse('https://ws.audioscrobbler.com/2.0/');

  final String username;
  final String passwordHash;
  final String _apiKey;
  final String _apiSecret;
  final String _sessionKey;
  final http.Client? _client;

  LastFM._(this.username, this.passwordHash, this._apiKey, this._apiSecret,
      this._sessionKey, this._client);

  /// Last.fm mobile login never sends the password itself, only its MD5
  static String hashPassword(String password) => _md5(password);

  static Future<LastFM> authenticate(
      {required String apiKey,
      required String apiSecret,
      required String username,
      required String passwordHash,
      http.Client? client}) async {
    Map data = await _call({
      'method': 'auth.getMobileSession',
      'api_key': apiKey,
      'username': username,
      'authToken': _md5(username + passwordHash),
    }, apiSecret, client, get: true);
    return LastFM._(username, passwordHash, apiKey, apiSecret,
        data['session']['key'].toString(), client);
  }

  Future<void> scrobble(
      {required String track,
      required String artist,
      String? album,
      DateTime? timestamp}) async {
    await _call({
      'method': 'track.scrobble',
      'api_key': _apiKey,
      'sk': _sessionKey,
      'track': track,
      'artist': artist,
      'album': ?album,
      'timestamp':
          ((timestamp ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000)
              .toString(),
      'chosenByUser': '0',
    }, _apiSecret, _client);
  }

  static Future<Map> _call(
      Map<String, String> params, String secret, http.Client? client,
      {bool get = false}) async {
    final body = {...params, 'api_sig': signature(params, secret), 'format': 'json'};
    final c = client ?? http.Client();
    final http.Response res;
    try {
      res = get
          ? await c.get(_endpoint.replace(queryParameters: body))
          : await c.post(_endpoint, body: body);
    } finally {
      if (client == null) c.close();
    }
    Map data = jsonDecode(utf8.decode(res.bodyBytes));
    if (data['error'] != null) {
      throw LastFMException(data['error'], '${data['message']}');
    }
    return data;
  }

  /// All parameters sorted by name, joined with the secret, MD5
  static String signature(Map<String, String> params, String secret) {
    final keys = params.keys.toList()..sort();
    return _md5(keys.map((k) => '$k${params[k]}').join() + secret);
  }

  static String _md5(String s) => md5.convert(utf8.encode(s)).toString();
}

class LastFMException implements Exception {
  final int code;
  final String message;
  LastFMException(this.code, this.message);

  @override
  String toString() => 'LastFM error $code: $message';
}
