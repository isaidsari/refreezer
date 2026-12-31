import 'package:flutter/services.dart';

/// Small Android features that don't need a plugin of their own.
/// Implemented in SystemChannel.java
class Native {
  static const MethodChannel _channel = MethodChannel('r.r.refreezer/system');

  /// Shared Music directory
  static Future<String> get musicDirectory async =>
      (await _channel.invokeMethod<String>('musicDirectory'))!;

  /// App directories on every mounted storage (internal, SD card, USB)
  static Future<List<String>> get storageDirectories async =>
      await _channel.invokeListMethod<String>('storageDirectories') ?? [];

  /// Free bytes on the storage holding [path], on the internal storage if null
  static Future<int> freeSpace([String? path]) async =>
      await _channel.invokeMethod<int>('freeSpace', {'path': path}) ?? 0;

  /// Cookies the login page has set for [url], as in a Cookie header
  static Future<String?> webCookies(String url) =>
      _channel.invokeMethod<String>('webCookies', {'url': url});

  /// Same as pressing the home button
  static Future<void> moveToBack() => _channel.invokeMethod('moveToBack');

  /// Show the equalizer of the phone for this audio session
  static Future<void> openEqualizer(int sessionId) =>
      _channel.invokeMethod('openEqualizer', {'session': sessionId});

  /// Tell equalizer apps that an audio session started or ended
  static Future<void> setAudioSession(int sessionId, {required bool active}) =>
      _channel.invokeMethod(
          'audioSession', {'session': sessionId, 'active': active});
}
