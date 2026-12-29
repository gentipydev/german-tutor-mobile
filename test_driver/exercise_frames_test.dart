// (What it is for: to print a table on the Mac.)
// ignore_for_file: avoid_print
import 'dart:math' as math;

import 'package:integration_test/integration_test_driver.dart';

/// What `integration_test/exercise_frames_test.dart` measured on the phone: a table of
/// it, and every single frame in `build/exercise_frames.json`.
Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    await writeResponseData(data, testOutputFilename: 'exercise_frames');
    print(tableOf(data));
  },
);

/// For each moment: how many frames it had; how many milliseconds they took to be built
/// and to be drawn (half of them at most, nine tenths, the slowest); and how many were
/// late, as one of the two took longer than the screen waits for a frame.
String tableOf(Map<String, dynamic> data) {
  final hertz = data['hertz'] as num, budget = 1e6 / hertz;
  String ms(num micros) => (micros / 1000).toStringAsFixed(1);
  String spread(List<int> micros) {
    final sorted = [...micros]..sort();
    return [
      for (final share in const [0.5, 0.9, 1.0])
        ms(sorted[((sorted.length - 1) * share).round()]),
    ].join(' / ');
  }

  String row(String moment, Map<String, dynamic> frames) {
    final built = (frames['build'] as List<dynamic>).cast<int>();
    final drawn = (frames['draw'] as List<dynamic>).cast<int>();
    final late = [
      for (final (i, micros) in built.indexed) math.max(micros, drawn[i]),
    ].where((micros) => micros > budget).length;
    return '| $moment | ${built.length} | ${spread(built)} | ${spread(drawn)} | $late |';
  }

  return [
    '| ${data['mode']}, ${hertz.round()} Hz: ${ms(budget)} ms a frame '
        '| frames | built: 50 %, 90 %, slowest | drawn: 50 %, 90 %, slowest | late |',
    '|---|---|---|---|---|',
    for (final MapEntry(key: moment, value: frames)
        in (data['moments'] as Map<String, dynamic>).entries)
      row(moment, frames as Map<String, dynamic>),
  ].join('\n');
}
