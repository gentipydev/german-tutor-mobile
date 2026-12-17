// Where a shipped clip's WAV master is (tools/audio/build_clips.py): the
// recordings the tests read, sample for sample what was recorded.
import 'dart:io';
import 'dart:typed_data';

/// The folder of the WAV masters, at the app's root; not bundled.
const mastersDir = 'audio_masters';

/// Where the masters of lines the app no longer says are kept
/// (tools/audio/build_clips.py builds nothing from it): the warm-up's three
/// lines per tutor, since 2026-12-17.
const retiredMastersDir = '$mastersDir/_retired';

/// Whether [master] is kept but not shipped.
bool isRetired(String master) => master.startsWith('$retiredMastersDir/');

/// The master of [clip], a path under `assets/` such as
/// `audio/greetings/hallo.m4a`: `audio_masters/greetings/hallo.wav`.
String masterOf(String clip) {
  if (!clip.startsWith('audio/') || !clip.endsWith('.m4a')) {
    throw ArgumentError.value(clip, 'clip', 'not a clip under assets/audio/');
  }
  final name = clip.substring('audio/'.length, clip.length - '.m4a'.length);
  return '$mastersDir/$name.wav';
}

/// The clip a master is shipped as: the other way round from [masterOf].
String clipOf(String master) {
  if (!master.startsWith('$mastersDir/') || !master.endsWith('.wav')) {
    throw ArgumentError.value(master, 'master', 'not a master');
  }
  final name = master.substring(
    mastersDir.length + 1,
    master.length - '.wav'.length,
  );
  return 'audio/$name.m4a';
}

/// The bytes of [clip]'s master.
Uint8List masterBytes(String clip) => File(masterOf(clip)).readAsBytesSync();
