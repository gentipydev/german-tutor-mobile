import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/api_client.dart';
import '../live/clip_frames.dart';
import '../live/voice_analyzer.dart';
import '../live/voice_clip.dart';
import '../notebook/notebook_api.dart';
import '../notebook/notebook_models.dart' show Json;
import '../widgets/tutor_lip_sync.dart';
import 'probe_audio.dart';

/// "Noch einmal sagen": after a call, up to three of the learner's own
/// sentences, corrected, in the tutor's voice. The backend picks them in the
/// conversation's review and has the tutor read them; the learner hears one,
/// says it, and hears both (`SayAgainScreen`).

/// Where a sentence is on its way to the tutor's voice.
enum SentenceVoice {
  /// The tutor is still reading it.
  coming,

  /// Its clip is there.
  ready,

  /// There is no clip: it isn't practised.
  none;

  static SentenceVoice of(Object? name) => switch (name) {
    'coming' => coming,
    'ready' => ready,
    _ => none,
  };
}

/// A clip as the backend sends it: IMA ADPCM, 4 bits a sample.
@immutable
class PackedClip {
  const PackedClip({
    required this.rate,
    required this.samples,
    required this.data,
  });

  static const codec = 'ima-adpcm';

  /// Null: none, or one this app can't read.
  static PackedClip? maybe(Object? json) {
    if (json is! Json || json['codec'] != codec) return null;
    final rate = json['rate'], samples = json['samples'], data = json['data'];
    if (rate is! int || rate <= 0 || samples is! int || data is! String) {
      return null;
    }
    try {
      final bytes = base64Decode(data);
      if (samples <= 0 || samples > bytes.length * 2) return null;
      return PackedClip(rate: rate, samples: samples, data: bytes);
    } on FormatException {
      return null;
    }
  }

  final int rate;
  final int samples;
  final Uint8List data;

  /// Its sound as PCM16, little-endian.
  Uint8List unpack() => imaAdpcmToPcm16(data, samples);
}

/// One sentence as the backend has it.
@immutable
class SentenceToSay {
  const SentenceToSay({
    required this.ord,
    required this.sentence,
    this.voice = SentenceVoice.none,
    this.clip,
  });

  static SentenceToSay? maybe(Object? json) {
    if (json is! Json) return null;
    final ord = json['ord'], sentence = json['sentence'];
    if (ord is! int || sentence is! String || sentence.trim().isEmpty) {
      return null;
    }
    return SentenceToSay(
      ord: ord,
      sentence: sentence.trim(),
      voice: SentenceVoice.of(json['voice']),
      clip: PackedClip.maybe(json['clip']),
    );
  }

  /// Its place among the conversation's sentences, from 0.
  final int ord;

  /// The learner's sentence as it is right.
  final String sentence;
  final SentenceVoice voice;
  final PackedClip? clip;
}

/// The sentences of a conversation, from the backend ([SayAgainApi]) or a
/// test. Failures are [ApiException]s.
abstract interface class SayAgainSource {
  /// The conversation's sentences, and the tutor starts reading them (once).
  Future<List<SentenceToSay>> ask(String talk);

  /// The same, as they are by now.
  Future<List<SentenceToSay>> read(String talk);

  /// The learner has said the sentence [ord]: the tutor brings one back in
  /// the next conversation.
  Future<void> practised(String talk, int ord);
}

/// The backend's routes. A learner's own: nothing is sent once [guard] says
/// that somebody else is signed in.
class SayAgainApi implements SayAgainSource {
  SayAgainApi(this._api, {this.guard});

  final ApiClient _api;
  final bool Function()? guard;

  static String pathOf(String talk) =>
      '${NotebookApi.conversationPath(talk)}/say-again';

  @override
  Future<List<SentenceToSay>> ask(String talk) async =>
      _sentences((await _api.send('POST', pathOf(talk), guard: guard)).json);

  @override
  Future<List<SentenceToSay>> read(String talk) async =>
      _sentences((await _api.get(pathOf(talk), guard: guard)).json);

  @override
  Future<void> practised(String talk, int ord) =>
      _api.send('POST', '${pathOf(talk)}/$ord/practised', guard: guard);

  static List<SentenceToSay> _sentences(Json? json) => [
    if (json?['sentences'] case final List<dynamic> all)
      for (final one in all) ?SentenceToSay.maybe(one),
  ];
}

/// A clip ready to play: its sound, and what the tutor's mouth does in it.
@immutable
class SentenceSound {
  const SentenceSound({
    required this.rate,
    required this.pcm,
    required this.frames,
  });

  /// Unpacks [clip] and works its frames out, as the clips that ship with the
  /// app had theirs made.
  factory SentenceSound.of(PackedClip clip) {
    final pcm = clip.unpack();
    return SentenceSound(
      rate: clip.rate,
      pcm: pcm,
      frames: voiceFramesOf(clip.rate, pcm),
    );
  }

  final int rate;

  /// PCM16, mono, little-endian.
  final Uint8List pcm;
  final List<VoiceFrame> frames;

  Duration get length =>
      Duration(microseconds: pcm.length ~/ 2 * 1000000 ~/ rate);
}

/// A sentence of the round, with the tutor's voice for it.
@immutable
class RoundSentence {
  const RoundSentence({
    required this.ord,
    required this.sentence,
    required this.sound,
  });

  final int ord;
  final String sentence;
  final SentenceSound sound;
}

/// What the learner practises after a call: one to three sentences.
@immutable
class SayAgainRound {
  const SayAgainRound({required this.talk, required this.sentences});

  /// The conversation they are from.
  final String talk;
  final List<RoundSentence> sentences;

  /// About a minute.
  static const most = 3;
}

/// Gets a conversation's round ready while its card shows. The sentences are
/// those the tutor has read: one without a clip, or with one the app can't
/// read, is left out (the phone's own voice says none, 2026-12-28).
class SayAgainDesk {
  SayAgainDesk(this._source, {this.waits = const [3, 2, 2, 3, 3, 4, 4, 5, 5]});

  final SayAgainSource _source;

  /// Seconds between two looks for the tutor's voice. After the last one the
  /// round goes on with what is there.
  final List<int> waits;

  /// The round of [talk]; null: there is none (nothing to say again, the
  /// tutor's voice for none of it, no network, or a backend that doesn't know
  /// it yet). Stops looking once it isn't [wanted] any more.
  Future<SayAgainRound?> roundOf(
    String talk, {
    required bool Function() wanted,
  }) async {
    List<SentenceToSay> sentences;
    try {
      sentences = await _source.ask(talk);
    } on ApiException catch (e) {
      debugPrint('SayAgainDesk: no sentences: $e');
      return null;
    }
    for (final wait in waits) {
      if (!sentences.any((s) => s.voice == SentenceVoice.coming)) break;
      await Future<void>.delayed(Duration(seconds: wait));
      if (!wanted()) return null;
      try {
        sentences = await _source.read(talk);
      } on ApiException catch (e) {
        // A look that failed: what is there stays, the next one may work.
        debugPrint('SayAgainDesk: a look failed: $e');
      }
    }
    final ready = <RoundSentence>[];
    for (final s in sentences) {
      if (ready.length == SayAgainRound.most) break;
      if (await _soundOf(s) case final sound?) {
        ready.add(
          RoundSentence(ord: s.ord, sentence: s.sentence, sound: sound),
        );
      }
    }
    if (ready.isEmpty || !wanted()) return null;
    return SayAgainRound(talk: talk, sentences: ready);
  }

  static Future<SentenceSound?> _soundOf(SentenceToSay sentence) async {
    final clip = sentence.clip;
    if (clip == null) return null;
    try {
      return await compute(SentenceSound.of, clip);
    } catch (e) {
      debugPrint('SayAgainDesk: a clip could not be read: $e');
      return null;
    }
  }

  /// The learner has said it. Only the tutor's next conversation depends on
  /// it, so a call that fails is let go.
  Future<void> practised(String talk, int ord) async {
    try {
      await _source.practised(talk, ord);
    } on ApiException catch (e) {
      debugPrint('SayAgainDesk: "practised" was not kept: $e');
    }
  }
}

/// A sentence in the tutor's voice on their face: a [VoiceClip] whose sound
/// came from the backend. The player needs a file, so there is one in the
/// app's temporary folder for as long as this clip lives.
class SentenceClip extends VoiceClip {
  SentenceClip(this._name, this._sound, TutorLipSync lipSync)
    : super('say again', lipSync);

  final String _name;
  final SentenceSound _sound;
  File? _file;
  bool _gone = false;

  @override
  Future<(List<VoiceFrame>, Source)> open() async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$_name.wav');
    if (!_gone) {
      _file = file;
      await file.writeAsBytes(
        PcmTakeRecorder.wavOf(_sound.pcm, _sound.rate),
        flush: true,
      );
      if (_gone) await _delete();
    }
    return (_sound.frames, DeviceFileSource(file.path));
  }

  @override
  Future<void> dispose() async {
    _gone = true;
    await super.dispose();
    await _delete();
  }

  Future<void> _delete() async {
    final file = _file;
    try {
      if (file != null && file.existsSync()) await file.delete();
    } catch (e) {
      debugPrint('SentenceClip: the file was not deleted: $e');
    }
  }
}

/// The first [samples] samples of IMA ADPCM [data] as PCM16 little-endian:
/// two samples a byte, the first in its low half; both states start at 0 (as
/// the backend packs them, `app/say_again/sound.py`).
Uint8List imaAdpcmToPcm16(Uint8List data, int samples) {
  final out = ByteData(samples * 2);
  var value = 0, index = 0;
  for (var i = 0; i < samples; i++) {
    final byte = data[i >> 1];
    final code = i.isEven ? byte & 15 : byte >> 4;
    final step = _steps[index];
    var change = step >> 3;
    if (code & 4 != 0) change += step;
    if (code & 2 != 0) change += step >> 1;
    if (code & 1 != 0) change += step >> 2;
    value = (code & 8 != 0 ? value - change : value + change).clamp(
      -32768,
      32767,
    );
    index = (index + _moves[code & 7]).clamp(0, _steps.length - 1);
    out.setInt16(i * 2, value, Endian.little);
  }
  return out.buffer.asUint8List();
}

const _moves = [-1, -1, -1, -1, 2, 4, 6, 8];

const _steps = [
  7,
  8,
  9,
  10,
  11,
  12,
  13,
  14,
  16,
  17,
  19,
  21,
  23,
  25,
  28,
  31,
  34,
  37,
  41,
  45,
  50,
  55,
  60,
  66,
  73,
  80,
  88,
  97,
  107,
  118,
  130,
  143,
  157,
  173,
  190,
  209,
  230,
  253,
  279,
  307,
  337,
  371,
  408,
  449,
  494,
  544,
  598,
  658,
  724,
  796,
  876,
  963,
  1060,
  1166,
  1282,
  1411,
  1552,
  1707,
  1878,
  2066,
  2272,
  2499,
  2749,
  3024,
  3327,
  3660,
  4026,
  4428,
  4871,
  5358,
  5894,
  6484,
  7132,
  7845,
  8630,
  9493,
  10442,
  11487,
  12635,
  13899,
  15289,
  16818,
  18500,
  20350,
  22385,
  24623,
  27086,
  29794,
  32767,
];
