import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Picks one representative color from cover art, used to tint the theme.
///
/// Images are resolved through the regular image cache (the same
/// [NetworkImage] the artwork widget shows), shrunk to [_sampleSize]², and
/// summarised by [dominantColor]. Results are cached per URL.
abstract final class CoverColors {
  static const int _sampleSize = 24;
  static const int _maxCached = 200;

  static final Map<String, Color?> _cache = {};
  static final Map<String, Future<Color?>> _pending = {};

  /// The color for [url] if it has already been computed.
  static Color? cached(String url) => _cache[url];

  /// Computes (or returns the cached) color for [url]. Completes with null
  /// when the image can't be loaded.
  static Future<Color?> of(String url) {
    if (url.isEmpty) {
      return SynchronousFuture(null);
    }
    if (_cache.containsKey(url)) {
      return SynchronousFuture(_cache[url]);
    }
    return _pending[url] ??= _load(url).then((color) {
      _pending.remove(url);
      if (_cache.length >= _maxCached) {
        _cache.clear();
      }
      return _cache[url] = color;
    });
  }

  static Future<Color?> _load(String url) async {
    try {
      final pixels = await _samplePixels(NetworkImage(url));
      return pixels == null ? null : dominantColor(pixels);
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _samplePixels(ImageProvider provider) {
    final completer = Completer<Uint8List?>();
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) async {
        stream.removeListener(listener);
        try {
          completer.complete(await _downsample(info.image));
        } catch (error) {
          completer.complete(null);
        } finally {
          info.dispose();
        }
      },
      onError: (_, _) {
        stream.removeListener(listener);
        completer.complete(null);
      },
    );
    stream.addListener(listener);
    return completer.future;
  }

  static Future<Uint8List?> _downsample(ui.Image image) async {
    const size = _sampleSize;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      const Rect.fromLTWH(0, 0, size + 0.0, size + 0.0),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final small = await recorder.endRecording().toImage(size, size);
    try {
      final data = await small.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data?.buffer.asUint8List();
    } finally {
      small.dispose();
    }
  }
}

/// Summarises RGBA [pixels] as one color.
///
/// Vivid pixels are grouped into 12 hue bands, weighted by saturation and
/// closeness to mid-lightness; the heaviest band's average wins. Covers with
/// almost no vivid pixels (greyscale, near-black) return their plain
/// average, so the theme stays neutral for them.
Color dominantColor(Uint8List pixels) {
  const bands = 12;
  final weight = List<double>.filled(bands, 0);
  final r = List<double>.filled(bands, 0);
  final g = List<double>.filled(bands, 0);
  final b = List<double>.filled(bands, 0);
  var count = 0;
  double sumR = 0, sumG = 0, sumB = 0;

  for (var i = 0; i + 3 < pixels.length; i += 4) {
    if (pixels[i + 3] < 128) {
      continue;
    }
    final pr = pixels[i], pg = pixels[i + 1], pb = pixels[i + 2];
    count++;
    sumR += pr;
    sumG += pg;
    sumB += pb;

    final hsl = HSLColor.fromColor(Color.fromARGB(255, pr, pg, pb));
    if (hsl.saturation < 0.25 || hsl.lightness < 0.12 || hsl.lightness > 0.88) {
      continue;
    }
    final w = hsl.saturation * (1 - (hsl.lightness - 0.5).abs() * 1.2);
    final band = (hsl.hue / (360 / bands)).floor() % bands;
    weight[band] += w;
    r[band] += pr * w;
    g[band] += pg * w;
    b[band] += pb * w;
  }

  if (count == 0) {
    return const Color(0xFF808080);
  }
  var best = 0;
  for (var i = 1; i < bands; i++) {
    if (weight[i] > weight[best]) {
      best = i;
    }
  }
  // Fewer than ~4% of pixels' worth of vivid color: treat as neutral.
  if (weight[best] < count * 0.04) {
    return Color.fromARGB(
      255,
      (sumR / count).round(),
      (sumG / count).round(),
      (sumB / count).round(),
    );
  }
  final w = weight[best];
  return Color.fromARGB(
    255,
    (r[best] / w).round().clamp(0, 255),
    (g[best] / w).round().clamp(0, 255),
    (b[best] / w).round().clamp(0, 255),
  );
}
