import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the tests compare exactly on the Mac, where the pictures and the sound
/// curves are made, and nearly on any other machine (GitHub's Linux runners):
/// there the same letters are drawn with other edges, and the same sums end in
/// other last digits. A thing that moved, changed its colour or its size is
/// still found.
final bool madeHere = Platform.isMacOS;

/// The same numbers: to the last digit on the Mac, else to a millionth.
Matcher sameNumbers(List<double?> values) => madeHere
    ? orderedEquals(values)
    : pairwiseCompare<double?, double?>(
        values,
        (a, b) => a == null || b == null ? a == b : (a - b).abs() <= 1e-6,
        'within a millionth of',
      );

/// Compares pictures by the mean colour of their tiles, [tile] pixels wide and
/// high, instead of pixel by pixel: letters drawn with other edges come out the
/// same, a word in another place doesn't.
class AlikePictures extends LocalFileComparator {
  AlikePictures(super.testFile);

  /// Eight points on a phone's screen of 3 pixels a point.
  static const tile = 24;

  /// How far one tile's mean may be off, of 255. (Of the 386 pictures the
  /// worst was 29 on Linux, 2026-12-21.)
  static const most = 40.0;

  /// How far all of them may be off together, on average. (The worst was 3.5:
  /// a page full of text.)
  static const onAverage = 4.0;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final kept = Uint8List.fromList(await getGoldenBytes(golden));
    final now = await _tiles(imageBytes), then = await _tiles(kept);
    if (now.width == then.width && now.height == then.height) {
      var worst = 0.0, sum = 0.0;
      for (var i = 0; i < now.means.length; i++) {
        final off = (now.means[i] - then.means[i]).abs();
        worst = math.max(worst, off);
        sum += off;
      }
      final mean = sum / now.means.length;
      if (Platform.environment['PICTURES_SAY'] != null) {
        debugPrint(
          'PICTURE $golden worst ${worst.toStringAsFixed(1)} '
          'mean ${mean.toStringAsFixed(3)}',
        );
      }
      if (worst <= most && mean <= onAverage) return true;
    }
    final result = await GoldenFileComparator.compareLists(imageBytes, kept);
    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }

  /// Whether two pictures (PNG) are the same but for how edges are drawn.
  static Future<bool> alike(Uint8List a, Uint8List b) async {
    final now = await _tiles(a), then = await _tiles(b);
    if (now.width != then.width || now.height != then.height) return false;
    var worst = 0.0, sum = 0.0;
    for (var i = 0; i < now.means.length; i++) {
      final off = (now.means[i] - then.means[i]).abs();
      worst = math.max(worst, off);
      sum += off;
    }
    return worst <= most && sum / now.means.length <= onAverage;
  }

  static Future<({int width, int height, Float64List means})> _tiles(
    Uint8List png,
  ) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final data = (await image.toByteData())!;
    final w = image.width, h = image.height;
    final across = (w / tile).ceil(), down = (h / tile).ceil();
    final means = Float64List(across * down * 3);
    final counts = Float64List(across * down);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final at = (y ~/ tile) * across + x ~/ tile;
        final from = (y * w + x) * 4;
        counts[at]++;
        for (var c = 0; c < 3; c++) {
          means[at * 3 + c] += data.getUint8(from + c);
        }
      }
    }
    for (var i = 0; i < counts.length; i++) {
      for (var c = 0; c < 3; c++) {
        means[i * 3 + c] /= counts[i];
      }
    }
    image.dispose();
    codec.dispose();
    return (width: w, height: h, means: means);
  }
}
