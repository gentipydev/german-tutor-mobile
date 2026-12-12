import 'dart:math' as math;

import 'expression_director.dart';
import 'voice_analyzer.dart';

/// Reads "how he's saying it" from played voice frames: phrase by phrase
/// pitch and loudness against his own running baseline.
///
/// Conservative on purpose: a cue only when it's clear, since text and
/// lesson cues outrank it anyway.
class ProsodyTracker {
  /// Silence that ends a phrase.
  static const phraseGapFrames = 20;

  /// Minimum frames between two emphasis cues (8 s).
  static const emphasisGapFrames = 800;

  double? _basePitch;
  double? _baseLevel;

  final _pitches = <double>[];
  double _levelSum = 0;
  int _audible = 0;
  int _silent = 0;
  int _sinceEmphasis = emphasisGapFrames;

  /// Adds one played frame; returns a cue when one is due.
  ProsodyCue? add(VoiceFrame f) {
    _sinceEmphasis++;
    if (f.level > 0) {
      _silent = 0;
      _audible++;
      _levelSum += f.level;
      final p = f.pitchHz;
      if (p != null) _pitches.add(p);
      return _emphasis(f);
    }
    if (_audible == 0) return null;
    if (++_silent < phraseGapFrames) return null;
    return _endPhrase();
  }

  ProsodyCue? _emphasis(VoiceFrame f) {
    final base = _basePitch, p = f.pitchHz;
    if (base == null || p == null) return null;
    if (_audible < 40 || _sinceEmphasis < emphasisGapFrames) return null;
    if (f.level > 0.92 && p > base * 1.3) {
      _sinceEmphasis = 0;
      return ProsodyCue.emphasis;
    }
    return null;
  }

  ProsodyCue? _endPhrase() {
    final pitches = List.of(_pitches);
    final level = _levelSum / _audible;
    final frames = _audible;
    _pitches.clear();
    _levelSum = 0;
    _audible = 0;
    _silent = 0;
    if (frames < 25 || pitches.length < 12) return null;

    final mean = pitches.reduce((a, b) => a + b) / pitches.length;
    final sd = math.sqrt(
      pitches.map((p) => (p - mean) * (p - mean)).reduce((a, b) => a + b) /
          pitches.length,
    );
    final cut = (pitches.length * 0.75).floor();
    final head = pitches.sublist(0, cut);
    final tail = pitches.sublist(cut);
    final headMean = head.reduce((a, b) => a + b) / head.length;
    final tailMean = tail.reduce((a, b) => a + b) / tail.length;

    final basePitch = _basePitch, baseLevel = _baseLevel;
    _basePitch = basePitch == null ? mean : basePitch * 0.8 + mean * 0.2;
    _baseLevel = baseLevel == null ? level : baseLevel * 0.8 + level * 0.2;
    if (basePitch == null || baseLevel == null) return null; // learning

    if (tailMean > headMean * 1.15) return ProsodyCue.rising;
    if (mean > basePitch * 1.1 && sd / mean > 0.14 && level > baseLevel) {
      return ProsodyCue.excited;
    }
    return null;
  }

  void reset() {
    _pitches.clear();
    _levelSum = 0;
    _audible = 0;
    _silent = 0;
  }
}
