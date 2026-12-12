import 'dart:math' as math;
import 'dart:typed_data';

/// What one 10 ms slice of a voice sounds like: everything the face can
/// derive from audio alone ("how he's saying it").
class VoiceFrame {
  const VoiceFrame({
    required this.rms,
    required this.level,
    required this.bands,
    required this.zcr,
    this.pitchHz,
  });

  /// Raw RMS, 0–1 of full scale.
  final double rms;

  /// Loudness normalised to the voice's own recent peak, 0–1, gated: what
  /// `TutorLipSync.pushLoudness` wants.
  final double level;

  /// Share of the energy in each [VoiceAnalyzer.bandEdges] band (sums to ~1).
  /// Roughly: [0] F1 low (o, u, m), [1] F1 high (a), [2] F2 (i, e),
  /// [3] palatal hiss (sch), [4] sibilant/air (s, f, z).
  final List<double> bands;

  /// Zero-crossing rate, crossings per sample (noise is high, vowels low).
  final double zcr;

  /// Fundamental frequency when the frame is voiced, else null.
  final double? pitchHz;

  bool get voiced => pitchHz != null;

  static const silent = VoiceFrame(
    rms: 0,
    level: 0,
    bands: [0.2, 0.2, 0.2, 0.2, 0.2],
    zcr: 0,
  );
}

/// Streaming analyser for mono PCM16: cuts the voice into [frame]s and
/// measures loudness, five spectral bands, zero crossings and pitch.
///
/// Pure Dart and cheap (five biquads plus a small autocorrelation on a
/// 8 kHz copy), so it runs on every audio delta as it arrives, ahead of
/// playback. That lookahead is what lets the mouth anticipate sounds.
class VoiceAnalyzer {
  VoiceAnalyzer({this.sampleRate = 24000})
    : _samplesPerFrame = sampleRate ~/ 100,
      _decimate = math.max(1, sampleRate ~/ 8000) {
    for (var i = 0; i < bandEdges.length; i++) {
      final (lo, hi) = bandEdges[i];
      final top = math.min(hi, sampleRate * 0.45);
      _filters.add(_Biquad.bandpass(sampleRate, lo, top));
    }
    _decimLowpass = _Biquad.lowpass(sampleRate, 1000);
  }

  static const frame = Duration(milliseconds: 10);

  /// Band edges in Hz. Chosen for German visemes, not for phonetics
  /// precision: they only need to tell the mouth shapes apart.
  static const bandEdges = [
    (180.0, 600.0),
    (600.0, 1300.0),
    (1500.0, 3000.0),
    (3000.0, 5000.0),
    (5000.0, 10000.0),
  ];

  /// Normalised levels below this count as silence (same as the clip demo).
  static const gate = 0.08;

  final int sampleRate;
  final int _samplesPerFrame;
  final int _decimate;
  final _filters = <_Biquad>[];
  late final _Biquad _decimLowpass;

  // Running frame accumulators.
  int _n = 0;
  double _sumSq = 0;
  final _bandSq = List<double>.filled(bandEdges.length, 0);
  int _crossings = 0;
  double _prev = 0;
  int _decimPhase = 0;

  // ~40 ms of 8 kHz history for pitch.
  static const _pitchWindow = 320;
  final _hist = Float64List(_pitchWindow);
  int _histFill = 0;
  int _histAt = 0;

  /// Slow peak follower the level is normalised to (attack fast, release
  /// over seconds), seeded with a typical speech RMS so the first syllable
  /// isn't wide open.
  double _peak = 0.08;
  static const _minPeak = 0.012;

  /// Feeds little-endian PCM16 [bytes]; returns the frames completed.
  List<VoiceFrame> addBytes(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final count = bytes.lengthInBytes ~/ 2;
    final samples = Float64List(count);
    for (var i = 0; i < count; i++) {
      samples[i] = data.getInt16(i * 2, Endian.little) / 32768.0;
    }
    return addSamples(samples);
  }

  List<VoiceFrame> addSamples(List<double> samples) {
    final out = <VoiceFrame>[];
    for (final x in samples) {
      _sumSq += x * x;
      for (var b = 0; b < _filters.length; b++) {
        final y = _filters[b].process(x);
        _bandSq[b] += y * y;
      }
      if ((x >= 0) != (_prev >= 0)) _crossings++;
      _prev = x;
      final lp = _decimLowpass.process(x);
      if (++_decimPhase >= _decimate) {
        _decimPhase = 0;
        _hist[_histAt] = lp;
        _histAt = (_histAt + 1) % _pitchWindow;
        if (_histFill < _pitchWindow) _histFill++;
      }
      if (++_n >= _samplesPerFrame) out.add(_finishFrame());
    }
    return out;
  }

  VoiceFrame _finishFrame() {
    final rms = math.sqrt(_sumSq / _n);
    final zcr = _crossings / _n;
    var total = 0.0;
    for (final e in _bandSq) {
      total += e;
    }
    final bands = [
      for (final e in _bandSq) total > 0 ? e / total : 1 / _bandSq.length,
    ];
    // Peak follower: 50 ms attack, 4 s release.
    final dt = _n / sampleRate;
    final tau = rms > _peak ? 0.05 : 4.0;
    _peak += (rms - _peak) * (1 - math.exp(-dt / tau));
    _peak = math.max(_peak, _minPeak);
    final x = (rms / (_peak * 0.9)).clamp(0.0, 1.0);
    final level = x < gate ? 0.0 : math.pow(x, 0.7).toDouble();
    final pitch = level > 0 ? _pitch() : null;

    _n = 0;
    _sumSq = 0;
    _bandSq.fillRange(0, _bandSq.length, 0);
    _crossings = 0;
    return VoiceFrame(
      rms: rms,
      level: level,
      bands: bands,
      zcr: zcr,
      pitchHz: pitch,
    );
  }

  /// Normalised autocorrelation over the last 40 ms at 8 kHz; 70–400 Hz.
  double? _pitch() {
    if (_histFill < _pitchWindow) return null;
    final rate = sampleRate / _decimate;
    final minLag = (rate / 400).floor();
    final maxLag = math.min((rate / 70).ceil(), _pitchWindow ~/ 2);
    // Unroll the ring once.
    final s = Float64List(_pitchWindow);
    for (var i = 0; i < _pitchWindow; i++) {
      s[i] = _hist[(_histAt + i) % _pitchWindow];
    }
    final n = _pitchWindow - maxLag;
    var e0 = 0.0;
    for (var i = 0; i < n; i++) {
      e0 += s[i] * s[i];
    }
    if (e0 <= 1e-9) return null;
    final r = Float64List(maxLag + 2);
    var best = 0.0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      var c = 0.0, e1 = 0.0;
      for (var i = 0; i < n; i++) {
        c += s[i] * s[i + lag];
        e1 += s[i + lag] * s[i + lag];
      }
      r[lag] = c / math.sqrt(e0 * e1 + 1e-12);
      if (r[lag] > best) best = r[lag];
    }
    if (best <= 0.55) return null;
    // The first strong peak is the period; later ones are its multiples
    // (picking the highest would often halve the pitch).
    for (var lag = minLag; lag <= maxLag; lag++) {
      final isPeak =
          r[lag] >= r[math.max(minLag, lag - 1)] && r[lag] >= r[lag + 1];
      if (isPeak && r[lag] >= best * 0.9) return rate / lag;
    }
    return null;
  }

  void reset() {
    _n = 0;
    _sumSq = 0;
    _bandSq.fillRange(0, _bandSq.length, 0);
    _crossings = 0;
    _histFill = 0;
    for (final f in _filters) {
      f.reset();
    }
    _decimLowpass.reset();
  }
}

/// RBJ cookbook biquad.
class _Biquad {
  _Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  factory _Biquad.bandpass(int rate, double lo, double hi) {
    final f0 = math.sqrt(lo * hi);
    final q = f0 / (hi - lo);
    final w = 2 * math.pi * f0 / rate;
    final alpha = math.sin(w) / (2 * q);
    final a0 = 1 + alpha;
    return _Biquad(
      alpha / a0,
      0,
      -alpha / a0,
      -2 * math.cos(w) / a0,
      (1 - alpha) / a0,
    );
  }

  factory _Biquad.lowpass(int rate, double f0) {
    final w = 2 * math.pi * f0 / rate;
    final alpha = math.sin(w) / (2 * 0.7071);
    final c = math.cos(w);
    final a0 = 1 + alpha;
    return _Biquad(
      (1 - c) / 2 / a0,
      (1 - c) / a0,
      (1 - c) / 2 / a0,
      -2 * c / a0,
      (1 - alpha) / a0,
    );
  }

  final double b0, b1, b2, a1, a2;
  double _x1 = 0, _x2 = 0, _y1 = 0, _y2 = 0;

  double process(double x) {
    final y = b0 * x + b1 * _x1 + b2 * _x2 - a1 * _y1 - a2 * _y2;
    _x2 = _x1;
    _x1 = x;
    _y2 = _y1;
    _y1 = y;
    return y;
  }

  void reset() => _x1 = _x2 = _y1 = _y2 = 0;
}
