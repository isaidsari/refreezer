import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

/// Small JSON files the app needs at start (settings, cache).
class JsonFile {
  static final Map<String, String> _next = {};
  static final Map<String, Future<void>> _writing = {};

  /// Replaces the file in one step: there is always a complete one, the old or the new, also when
  /// the app is closed in the middle. Saves that come in while one is running are written after it,
  /// only the newest of them.
  static Future<void> write(String path, Object? data) {
    _next[path] = jsonEncode(data);
    return _writing[path] ??= _writeAll(path);
  }

  static Future<void> _writeAll(String path) async {
    try {
      while (_next.containsKey(path)) {
        final text = _next.remove(path)!;
        final tmp = File('$path.tmp');
        await tmp.writeAsString(text, flush: true);
        await tmp.rename(path);
      }
    } finally {
      _writing.remove(path);
    }
  }

  /// Null if there is no file, or only a broken one (which is set aside as `.broken`)
  static Future<Map<String, dynamic>?> read(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (e, st) {
      Logger.root.severe('Unreadable file, starting without it: $path', e, st);
      try {
        await file.rename('$path.broken');
      } catch (_) {}
      return null;
    }
  }
}
