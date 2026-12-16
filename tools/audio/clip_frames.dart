// Writes the frames file of each clip (lib/live/clip_frames.dart) from its
// WAV master, with the app's own analysers, so what ships is exactly what
// the app read from the WAV before. Run by tools/audio/build_clips.py, from
// the app's root:
//
//     dart run tools/audio/clip_frames.dart < jobs.tsv
//
// Each line of the input: `voice` or `envelope`, the master, the frames file
// to write, separated by tabs.
import 'dart:convert';
import 'dart:io';

import 'package:german_tutor_mobile/live/clip_frames.dart';

Future<void> main() async {
  var written = 0;
  await for (final line
      in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.trim().isEmpty) continue;
    final [kind, master, out] = line.split('\t');
    final wav = File(master).readAsBytesSync();
    final file = switch (kind) {
      'voice' => FramesFile.voiceOf(wav),
      'envelope' => FramesFile.envelopeOf(wav),
      _ => throw ArgumentError('Unknown kind $kind for $master'),
    };
    File(out)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(file.encode());
    written++;
  }
  stdout.writeln('frames: $written files');
}
