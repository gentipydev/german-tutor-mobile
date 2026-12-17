import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import '../tutors/tutor_choice.dart';
import 'probe_audio.dart';

/// Probe's recogniser (the course, phase 3, decided 2026-12-17): Whisper
/// "tiny" on the phone (whisper.cpp through `whisper_ggml`), told the line
/// the learner tries to say. Measured on Emma's 104 recorded lines of A0–A2
/// (report/asr_eval.json, asr_prompt_eval.json): with the line as its
/// prompt, most content words heard in 99 % of lines, no false "yes" when
/// another line was the prompt, 0.18 s for a 3 s line on two Mac cores.
///
/// Private: the take and the words never leave the phone. The model (78 MB)
/// is never bundled: Probe offers it once ([RecognitionOffer]); until it is
/// on the phone, and whenever it can't help, the learner rates their own
/// take, as without it.
abstract interface class SpeechModel {
  /// Its size, for the offer ("78 MB").
  int get bytes;

  /// Whether it is on the phone.
  Future<bool> present();

  /// Downloads it (once; checked against its published SHA-256). Throws if
  /// it can't.
  Future<void> download();

  /// The words of [wav] (16 kHz mono), told the line tried ([prompt]).
  Future<String?> transcribe(String wav, {required String prompt});

  /// Frees it from memory.
  Future<void> release();
}

/// Whisper tiny, multilingual, read in German.
class WhisperTiny implements SpeechModel {
  WhisperTiny([WhisperController? controller])
    : _whisper = controller ?? WhisperController();

  final WhisperController _whisper;
  static const _model = WhisperModel.tiny;

  @override
  int get bytes => _model.sizeBytes;

  @override
  Future<bool> present() async {
    try {
      final file = File(await _whisper.getPath(_model));
      return file.existsSync() && file.lengthSync() == _model.sizeBytes;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> download() => _whisper.downloadModel(_model);

  @override
  Future<String?> transcribe(String wav, {required String prompt}) async {
    final result = await _whisper.transcribe(
      model: _model,
      audioPath: wav,
      lang: 'de',
      initialPrompt: prompt,
      noContext: true,
      suppressNonSpeechTokens: true,
      keepModelLoaded: true,
    );
    return result?.transcription.text.trim();
  }

  @override
  Future<void> release() => _whisper.releaseModel();
}

/// What the learner said about recognition, and where the model is: asked
/// once in Probe ("Mithören lassen?"), kept on the device. Downloading never
/// blocks the scene.
class RecognitionOffer extends ChangeNotifier {
  RecognitionOffer({required this.store, required this.model});

  final ChoiceStore store;
  final SpeechModel model;

  static const key = 'probe.recognition';

  /// Null: not asked yet; true: wanted; false: declined.
  bool? get choice => _choice;
  bool? _choice;

  /// The model is on the phone.
  bool get present => _present;
  bool _present = false;

  /// It is on its way.
  bool get downloading => _downloading;
  bool _downloading = false;

  /// The last download failed (said quietly; asked again next time).
  bool get failed => _failed;
  bool _failed = false;

  bool _loaded = false;
  bool get loaded => _loaded;

  /// Reads the device's choice and whether the model is there.
  Future<void> load() async {
    if (_loaded) return;
    String? saved;
    try {
      saved = await store.read(key);
    } catch (e) {
      // No store to keep the answer in: not offered (the scene runs as
      // without recognition).
      debugPrint('RecognitionOffer: the choice can\'t be read: $e');
      saved = 'off';
    }
    _choice = switch (saved) {
      'on' => true,
      'off' => false,
      _ => null,
    };
    _present = await model.present();
    _loaded = true;
    notifyListeners();
    // Wanted, not yet there (a download cut short): on its way again.
    if (_choice == true && !_present) unawaited(_download());
  }

  /// Whether the offer shows: not asked yet.
  bool get asks => _loaded && _choice == null;

  /// Whether takes are checked now.
  bool get ready => _choice == true && _present;

  /// "Ja, laden".
  Future<void> accept() async {
    _choice = true;
    notifyListeners();
    await store.write(key, 'on');
    await _download();
  }

  /// "Nein, danke": not asked again; the settings' row ("Mithören in der
  /// Probe") turns it on later.
  Future<void> decline() async {
    _choice = false;
    notifyListeners();
    await store.write(key, 'off');
  }

  Future<void> _download() async {
    if (_downloading || _present) return;
    _downloading = true;
    _failed = false;
    notifyListeners();
    try {
      await model.download();
      _present = await model.present();
    } catch (e) {
      debugPrint('RecognitionOffer: the model did not come: $e');
      _failed = true;
    }
    _downloading = false;
    notifyListeners();
  }

  /// "78 MB".
  String get size => '${(model.bytes / 1e6).round()} MB';
}

/// [LineRecognizer] on the phone, while the learner wants it and the model
/// is there. A slow answer (over [patience]) counts as none.
class OfflineRecognizer implements LineRecognizer {
  OfflineRecognizer(this.offer, {this.patience = const Duration(seconds: 5)});

  final RecognitionOffer offer;
  final Duration patience;

  @override
  Future<bool> available() async => offer.ready;

  @override
  Future<String?> hear(String take, {required String expected}) async {
    if (!offer.ready) return null;
    try {
      return await offer.model
          .transcribe(take, prompt: expected)
          .timeout(patience, onTimeout: () => null);
    } catch (e) {
      debugPrint('OfflineRecognizer: $e');
      return null;
    }
  }

  @override
  bool get leavesPhone => false;

  @override
  Future<void> release() => offer.model.release();
}
