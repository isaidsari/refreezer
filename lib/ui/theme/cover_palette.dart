import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:material_color_utilities/material_color_utilities.dart';

/// Two seeds read from a cover: what fills it and what stands out in it.
class CoverPalette {
  final Color dominant;
  final Color? accent; //null for grey covers
  const CoverPalette(this.dominant, this.accent);

  static Future<CoverPalette> fromImage(ui.Image image) async {
    final data = await image.toByteData();
    final bytes = data!.buffer.asUint8List();
    final step = math.max(1, (bytes.length ~/ 4) ~/ 12000);
    final px = <int>[];
    for (int i = 0; i + 3 < bytes.length; i += 4 * step) {
      if (bytes[i + 3] < 200) continue;
      px.add(0xff000000 | bytes[i] << 16 | bytes[i + 1] << 8 | bytes[i + 2]);
    }
    final q = await QuantizerCelebi().quantize(px, 64);
    final total = q.colorToCount.values.fold<int>(0, (a, b) => a + b);
    final c = [
      for (final e in q.colorToCount.entries)
        (Hct.fromInt(e.key), e.value / total),
    ];

    double near(double hue) => c.fold(
      0.0,
      (s, e) => s + (e.$1.chroma > 8 && _diff(e.$1.hue, hue) < 25 ? e.$2 : 0),
    );
    final dom = c.reduce((a, b) {
      double score((Hct, double) e) => e.$1.chroma < 8
          ? e.$2 * .5
          : near(e.$1.hue) * .6 + e.$2 + e.$1.chroma / 900;
      return score(a) >= score(b) ? a : b;
    }).$1;

    Hct? best;
    double bestScore = 0;
    for (final (h, p) in c) {
      if (h.chroma < 24 || h.tone < 18 || h.tone > 96) continue;
      final share = near(h.hue);
      if (share < .008) continue;
      final away = dom.chroma < 8
          ? 1.0
          : (.55 + .45 * math.min(1, _diff(h.hue, dom.hue) / 70));
      final s =
          math.min(h.chroma, 72) / 72 * math.pow(share, .22) * away + p * .1;
      if (s > bestScore) (best, bestScore) = (h, s);
    }
    return CoverPalette(
      Color(dom.toInt()),
      best == null ? null : Color(best.toInt()),
    );
  }

  static Future<CoverPalette> fromProvider(ImageProvider provider) async {
    final completer = Completer<ui.Image>();
    final stream = ResizeImage(
      provider,
      width: 128,
    ).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        if (!completer.isCompleted) completer.complete(info.image.clone());
        info.dispose();
      },
      onError: (e, st) {
        if (!completer.isCompleted) completer.completeError(e, st);
      },
    );
    stream.addListener(listener);
    try {
      final image = await completer.future.timeout(const Duration(seconds: 15));
      try {
        return await fromImage(image);
      } finally {
        image.dispose();
      }
    } finally {
      stream.removeListener(listener);
    }
  }

  static double _diff(double a, double b) => 180 - ((a - b).abs() - 180).abs();

  /// Colors for a whole screen. Surfaces take the hue of the cover, unless
  /// [surface] gives them another one, and [black] keeps the page itself black.
  ColorScheme scheme(
    Brightness brightness, {
    required Color fallback,
    Color? surface,
    bool black = false,
  }) {
    final d = Hct.fromInt(dominant.toARGB32());
    final a = Hct.fromInt((accent ?? fallback).toARGB32());
    final f = surface == null ? d : Hct.fromInt(surface.toARGB32());
    //A grey cover (or a grey picked by hand) stays grey
    final dc = d.chroma < 8 ? 3.0 : d.chroma.clamp(12, 26).toDouble();
    final ac = a.chroma < 6 ? a.chroma : a.chroma.clamp(36, 76).toDouble();
    final fc = surface == null ? dc : math.min(f.chroma, 8.0);

    Color hct(double hue, double chroma, double tone) =>
        Color(Hct.from(hue, chroma, tone).toInt());
    Color s(double tone, [double k = 1]) => hct(f.hue, fc * k, tone);
    Color c(double tone, [double k = 1]) => hct(d.hue, dc * k, tone);
    Color p(double tone, [double k = 1]) => hct(a.hue, ac * k, tone);

    final base = ColorScheme.fromSeed(
      seedColor: accent ?? fallback,
      brightness: brightness,
    );
    if (brightness == Brightness.light) {
      return base.copyWith(
        primary: p(42),
        onPrimary: Colors.white,
        primaryContainer: c(88, .8),
        onPrimaryContainer: c(12),
        secondary: p(42),
        onSecondary: Colors.white,
        secondaryContainer: c(90, .7),
        onSecondaryContainer: c(15),
        surface: s(97.5, .25),
        onSurface: s(10, .5),
        onSurfaceVariant: s(38, .6),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: s(95.5, .35),
        surfaceContainer: s(93.5, .45),
        surfaceContainerHigh: s(91.5, .5),
        surfaceContainerHighest: s(88.5, .6),
        outline: s(50, .5),
        outlineVariant: s(82, .5),
        surfaceTint: Colors.transparent,
      );
    }
    return base.copyWith(
      primary: p(78),
      onPrimary: p(12, .5),
      primaryContainer: c(24, 1.25),
      onPrimaryContainer: c(94, .3),
      secondary: p(78),
      onSecondary: p(12, .5),
      secondaryContainer: c(26),
      onSecondaryContainer: c(92, .35),
      surface: black ? Colors.black : s(8),
      onSurface: s(95, .2),
      onSurfaceVariant: s(78, .4),
      surfaceContainerLowest: s(black ? 0 : 4),
      surfaceContainerLow: s(black ? 7 : 11.5),
      surfaceContainer: s(black ? 10 : 14.5),
      surfaceContainerHigh: s(black ? 14 : 18.5),
      surfaceContainerHighest: s(black ? 19 : 23.5),
      outline: s(55, .5),
      outlineVariant: s(28, .8),
      surfaceTint: Colors.transparent,
    );
  }
}
