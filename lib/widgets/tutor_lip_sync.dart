import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'tutor_mouth.dart' show MouthMixer;

/// Mouth shapes the lip sync asks for, one per kind of sound. The flex mouth
/// ([MouthMixer]) turns them into how far the jaw opens
/// and how the lips are shaped; Rive itself only gets `rest` or `flex`.
///
/// - [rest]: lip sync is off; the mood's own mouth shows (a grin, a smile).
/// - [open]: a dropped-jaw vowel (*a*), opened by the level. Capped low, it
///   also stands in for the unstressed *e* ([VisemeSpan.schwaLevel]).
/// - [wide]: spread lips, teeth showing (*e*, *ä*), opened by the level.
/// - [round]: rounded, pulled-in lips (*o*, *u*, *ö*, *ü*, *eu*), opened by
///   the level.
/// - [closed]: lips together, at rest between words; the level is ignored.
/// - [fv]: upper teeth on the lower lip (*f*, *v*, *w*, *ph*, *qu*), opened by
///   the level.
/// - [tongue]: tongue tip raised behind the teeth (*l*, *t*, *d*, *n*, *s*,
///   *z*, *ß*).
/// - [sh]: rounded lips with teeth showing (*sch*, and the *s* of a word's
///   first *st* or *sp*).
/// - [ee]: a wider spread than [wide] (*i*, *ie*, *j*).
/// - [bmp]: firmly pressed lips (*m*, *b*, *p*); the level is ignored.
enum TutorViseme { rest, open, wide, round, closed, fv, tongue, sh, ee, bmp }

/// One mouth shape in a German text: [viseme] for the letters from [start]
/// to [end] (exclusive), as indexes into the text.
///
/// [maxLevel] caps how far the shape opens (1: no cap). Pass it to
/// [TutorLipSync.set] with the shape.
@immutable
class VisemeSpan {
  const VisemeSpan(this.start, this.end, this.viseme, {this.maxLevel = 1});

  final int start;
  final int end;
  final TutorViseme viseme;
  final double maxLevel;

  /// The cap for an unstressed *e* (the schwa of *bitte*, *haben*,
  /// *Apfel*): a relaxed, slightly open mouth, [TutorViseme.open] with the
  /// jaw only a little down. [TutorViseme.rest] can't stand in for it: that
  /// would hand the mouth back to the mood in the middle of a word.
  static const schwaLevel = 0.3;

  /// The cap for the *-er* of *Mutter* (\[ɐ\]), a little more open.
  static const schwaRLevel = 0.4;

  @override
  bool operator ==(Object other) =>
      other is VisemeSpan &&
      other.start == start &&
      other.end == end &&
      other.viseme == viseme &&
      other.maxLevel == maxLevel;

  @override
  int get hashCode => Object.hash(start, end, viseme, maxLevel);

  @override
  String toString() =>
      'VisemeSpan($start–$end ${viseme.name}'
      '${maxLevel < 1 ? ' ≤ $maxLevel' : ''})';
}

/// The mouth shapes for German [text] (a word or a phrase, any case), in
/// speaking order, read from its spelling.
///
/// Letters outside every span keep the shape before them. Neighbouring
/// spans with the same shape merge (the *n* of *bin* and the *N* of *Nico*
/// are one long *n*), but not across a pause (`. , ; : ! ? …`).
///
/// - **Vowels:** *a* → open; *e*, *ee*, *ä* → wide; *i*, *ie* → ee; *o*,
///   *u*, *ö*, *ü*, *eu*, *äu* → round. *ei*/*ai* are two shapes in a row,
///   open → ee, and *au* is open → round.
/// - **Consonants:** *m*, *b*, *p* → bmp; *f*, *v*, *w*, *ph*, *qu* → fv;
///   *t*, *d*, *n*, *l*, *s*, *z*, *ß* → tongue; *j* → ee; *sch* → sh.
///   *pf* is bmp → fv, and *tsch*/*dsch* are tongue → sh. The *s* of a
///   word's first *st* or *sp* is sh (*Stein*, *Sport*). A double letter
///   is one sound (*ss*, *tt*, *mm*, *ck*, *tz*).
/// - **No lip shape of their own:** *k*, *g*, *ch*, *r*, *ng* and *h* (and
///   *c* said as k, and the *n* of *nk*). A run of them takes the shape of
///   the vowel right after it (*Kuh*, *Kraft*, *Nico*), or keeps the shape
///   before it when a consonant or the word's end follows (*ach*, *Buch*,
///   *nicht*). *chs* and *x* are k + s (*sechs*). An *h* after a vowel is
///   silent and keeps the shape before it (*Sohn*, *fahren*).
/// - **Unstressed e:** the last *e* of a word ending in *-e*, *-en*, *-el*
///   or *-er* opens only a little ([VisemeSpan.schwaLevel]; *-er* a bit
///   more), when an earlier vowel in the word carries the stress (*bitte*,
///   *haben*, *Mutter*; not *den*, *wer*).
///
/// It reads spelling, not pronunciation, so some words come out wrong:
/// prefixes and compounds (*verstehen* and *Beispiel* have a sh too),
/// stressed endings (*Hotel*) and loanwords (*Chef*, *Handy*).
List<VisemeSpan> germanVisemes(String text) {
  final lower = _lowerCase(text);
  final spans = <VisemeSpan>[];
  var paused = false;
  var i = 0;
  while (i < lower.length) {
    if (!_letter.hasMatch(lower[i])) {
      if (_pauses.contains(lower[i])) paused = true;
      i++;
      continue;
    }
    var end = i + 1;
    while (end < lower.length && _letter.hasMatch(lower[end])) {
      end++;
    }
    for (final sound in _word(lower, i, end)) {
      final viseme = sound.viseme;
      if (viseme == null) continue; // keeps the shape before it
      final last = spans.isEmpty ? null : spans.last;
      if (last != null &&
          !paused &&
          last.viseme == viseme &&
          last.maxLevel == sound.maxLevel) {
        spans[spans.length - 1] = VisemeSpan(
          last.start,
          sound.end,
          viseme,
          maxLevel: sound.maxLevel,
        );
      } else {
        spans.add(
          VisemeSpan(sound.start, sound.end, viseme, maxLevel: sound.maxLevel),
        );
      }
      paused = false;
    }
    i = end;
  }
  return spans;
}

/// The shapes of one German [sound] on its own (a letter or letter group,
/// any case), in order: usually one; two for *ei*/*ai*, *au*, *pf* and
/// *tsch*; none for *k*, *g*, *ch*, *r*, *ng* and *h*, whose shape comes
/// from the vowel after them (see [germanVisemes]).
List<TutorViseme> visemesForSound(String sound) => [
  for (final span in germanVisemes(sound)) span.viseme,
];

final _letter = RegExp(r'\p{L}', unicode: true);

/// Characters that mark a pause, so shapes on either side don't merge.
const _pauses = '.,;:!?…–—';

/// Consonants that are one sound when doubled.
const _doubles = 'bdfgklmnprstz';

/// [text] in lower case, letter for letter, so indexes still match.
String _lowerCase(String text) {
  final lower = text.toLowerCase();
  if (lower.length == text.length) return lower;
  return [
    for (final c in text.split(''))
      c.toLowerCase().length == 1 ? c.toLowerCase() : c,
  ].join();
}

/// How a sound shapes the lips.
enum _Kind {
  /// Its own shape, which a run of [context] sounds before it borrows.
  vowel,

  /// Its own shape.
  consonant,

  /// *k*, *g*, *ch*, *r*, *ng*, *h*: the shape of the vowel after it, or
  /// the one before it.
  context,

  /// A silent *h*, or a letter without a rule: the shape before it.
  silent,
}

class _Sound {
  _Sound(this.start, this.end, this.kind, [this.viseme]);

  final int start;
  final int end;
  final _Kind kind;
  TutorViseme? viseme;
  double maxLevel = 1;

  /// A single-letter *e*, the only vowel that can be unstressed here.
  bool plainE = false;
}

/// Spellings of more than one letter, as one or two sounds:
/// (letters, kind, shape) for each.
const _groups = <String, List<(int, _Kind, TutorViseme?)>>{
  'tsch': [
    (1, _Kind.consonant, TutorViseme.tongue),
    (3, _Kind.consonant, TutorViseme.sh),
  ],
  'dsch': [
    (1, _Kind.consonant, TutorViseme.tongue),
    (3, _Kind.consonant, TutorViseme.sh),
  ],
  'sch': [(3, _Kind.consonant, TutorViseme.sh)],
  'chs': [(2, _Kind.context, null), (1, _Kind.consonant, TutorViseme.tongue)],
  'ch': [(2, _Kind.context, null)],
  'ck': [(2, _Kind.context, null)],
  'ng': [(2, _Kind.context, null)],
  'qu': [(2, _Kind.consonant, TutorViseme.fv)],
  'ph': [(2, _Kind.consonant, TutorViseme.fv)],
  'pf': [
    (1, _Kind.consonant, TutorViseme.bmp),
    (1, _Kind.consonant, TutorViseme.fv),
  ],
  'tz': [(2, _Kind.consonant, TutorViseme.tongue)],
  'ei': [(1, _Kind.vowel, TutorViseme.open), (1, _Kind.vowel, TutorViseme.ee)],
  'ai': [(1, _Kind.vowel, TutorViseme.open), (1, _Kind.vowel, TutorViseme.ee)],
  'au': [
    (1, _Kind.vowel, TutorViseme.open),
    (1, _Kind.vowel, TutorViseme.round),
  ],
  'eu': [(2, _Kind.vowel, TutorViseme.round)],
  'äu': [(2, _Kind.vowel, TutorViseme.round)],
  'ie': [(2, _Kind.vowel, TutorViseme.ee)],
  'aa': [(2, _Kind.vowel, TutorViseme.open)],
  'ee': [(2, _Kind.vowel, TutorViseme.wide)],
  'oo': [(2, _Kind.vowel, TutorViseme.round)],
};

/// The sounds of the word `s[from, to)` (lower case), with their shapes.
List<_Sound> _word(String s, int from, int to) {
  final sounds = <_Sound>[];
  var i = from;
  // A word's first st or sp starts with sch (Stein, Sport).
  if (i + 2 <= to && (s.startsWith('st', i) || s.startsWith('sp', i))) {
    sounds.add(_Sound(i, i + 1, _Kind.consonant, TutorViseme.sh));
    i++;
  }
  next:
  while (i < to) {
    for (final length in const [4, 3, 2]) {
      if (i + length > to) continue;
      final parts = _groups[s.substring(i, i + length)];
      if (parts == null) continue;
      for (final (letters, kind, viseme) in parts) {
        sounds.add(_Sound(i, i + letters, kind, viseme));
        i += letters;
      }
      continue next;
    }
    final c = s[i];
    final after = i + 1 < to ? s[i + 1] : '';
    final afterVowel = sounds.isNotEmpty && sounds.last.kind == _Kind.vowel;
    final (kind, viseme) = switch (c) {
      'a' => (_Kind.vowel, TutorViseme.open),
      'e' || 'ä' || 'é' || 'è' || 'ê' => (_Kind.vowel, TutorViseme.wide),
      'i' => (_Kind.vowel, TutorViseme.ee),
      'o' || 'ö' || 'u' || 'ü' => (_Kind.vowel, TutorViseme.round),
      'm' || 'b' || 'p' => (_Kind.consonant, TutorViseme.bmp),
      'f' || 'v' || 'w' => (_Kind.consonant, TutorViseme.fv),
      // x is k + s; the k keeps the shape before it.
      't' ||
      'd' ||
      'l' ||
      's' ||
      'z' ||
      'ß' ||
      'x' => (_Kind.consonant, TutorViseme.tongue),
      // The n of nk is [ŋ] (danke), said with the tongue's back.
      'n' when after == 'k' => (_Kind.context, null),
      'n' => (_Kind.consonant, TutorViseme.tongue),
      'j' => (_Kind.consonant, TutorViseme.ee),
      // c is [ts] before e, i, ä, y (Cent), and [k] otherwise (Nico).
      'c' when after.isNotEmpty && 'eiäy'.contains(after) => (
        _Kind.consonant,
        TutorViseme.tongue,
      ),
      'c' || 'k' || 'g' || 'r' || 'q' => (_Kind.context, null),
      'h' when afterVowel => (_Kind.silent, null),
      'h' => (_Kind.context, null),
      _ => (_Kind.silent, null),
    };
    final length = after == c && _doubles.contains(c) ? 2 : 1;
    sounds.add(_Sound(i, i + length, kind, viseme)..plainE = c == 'e');
    i += length;
  }

  // The unstressed e of -e, -en, -el, -er, when an earlier vowel carries
  // the stress.
  final vowels = [
    for (final sound in sounds)
      if (sound.kind == _Kind.vowel) sound,
  ];
  if (vowels.length > 1 && vowels.last.plainE) {
    final e = vowels.last;
    final ending = s.substring(e.end, to);
    if (const {'', 'n', 'l', 'r'}.contains(ending)) {
      e
        ..viseme = TutorViseme.open
        ..maxLevel = ending == 'r'
            ? VisemeSpan.schwaRLevel
            : VisemeSpan.schwaLevel;
    }
  }

  // A run of k, g, ch, r, ng, h takes the shape of the vowel right after
  // it; with a consonant or the word's end after it, it keeps the shape
  // before it (no shape here).
  for (var k = 0; k < sounds.length; k++) {
    if (sounds[k].kind != _Kind.context) continue;
    var end = k + 1;
    while (end < sounds.length && sounds[end].kind == _Kind.context) {
      end++;
    }
    if (end < sounds.length && sounds[end].kind == _Kind.vowel) {
      final vowel = sounds[end];
      for (var r = k; r < end; r++) {
        sounds[r]
          ..viseme = vowel.viseme
          ..maxLevel = vowel.maxLevel;
      }
    }
    k = end - 1;
  }
  return sounds;
}

/// Live lip-sync input for `TutorCharacter`: a mouth [viseme] and how far it
/// is open, [level] 0–1, usually the voice's loudness.
///
/// Feed it from the voice stream with [pushLoudness] (smoothed) or set
/// [level] directly. With only loudness (no phoneme timing) use
/// [TutorViseme.open] while speaking and [TutorViseme.rest] after. With the
/// words and their timing, [germanVisemes] gives the shapes; set each with
/// its cap ([maxLevel]).
///
/// [held] marks a deliberate pose for the student to copy, e.g. the rounded
/// mouth for *ü* in a pronunciation drill: the mouth takes the shape fully
/// and keeps it. With reduce motion on, the face only shows held poses, still;
/// live lip movement is skipped.
class TutorLipSync extends ChangeNotifier {
  TutorLipSync({TutorViseme viseme = TutorViseme.rest, double level = 0}) {
    _viseme = viseme;
    _level = level.clamp(0.0, 1.0);
  }

  /// Rise time constant: the mouth opens quickly on a syllable.
  static const attack = Duration(milliseconds: 35);

  /// Fall time constant: it closes a little slower, so it doesn't chatter.
  static const release = Duration(milliseconds: 90);

  /// How far ahead of the sound the face wants its shapes. Whatever follows
  /// a voice (a clip, a live lesson) reads the shape for this much later
  /// than what is heard: real mouths shape a sound slightly before it's
  /// heard, and a mouth that eases into each shape has to start earlier
  /// still.
  Duration lead = MouthMixer.lead;

  /// How much later than [viseme] the shape in [ahead] comes.
  static const aheadBy = Duration(milliseconds: 50);

  /// How much later than [viseme] the shape in [aheadLips] comes: the lips
  /// aim for it, so every lip shape (rounded, spread) is on the face that
  /// much before the jaw's.
  ///
  /// Until 2026-12-10 the lips aimed for [ahead], 50 ms on. The round mouth
  /// of an o or u then came a median 73 ms before its vowel and was gone
  /// again 26 ms into a short one: of the 296 a, o, u of 100 ms or more in
  /// the recorded lines, 23 showed their picture for less than half of their
  /// own sound. At 20 ms it comes 47 ms before the vowel, the lips are
  /// roundest 13 ms after its middle, and 3 are under half. Measured over
  /// all 75 lines with tools/face_check/voice_clean_2026_12_10/lipsync
  /// (AHEAD_MS). An m, b, p still gets its warning from [ahead].
  static const lipsAheadBy = Duration(milliseconds: 20);

  /// The shape that comes next, [aheadBy] later than [viseme], when the
  /// driver knows it (a recording's hand-timed track); null when the shapes
  /// are guessed from the sound. A mouth that eases starts closing for an
  /// m, b, p with it, and rounding for an o.
  TutorViseme? ahead;

  /// The shape the lips aim for, [lipsAheadBy] later than [viseme], when
  /// the driver knows it; null leaves them [ahead].
  TutorViseme? aheadLips;

  TutorViseme _viseme = TutorViseme.rest;
  double _level = 0;
  double _maxLevel = 1;
  bool _held = false;

  TutorViseme get viseme => _viseme;

  /// How far the mouth should open, 0–1: the loudness, or a set level.
  double get level => _level;

  /// The most the current shape opens, 0–1 (1: no cap). It comes with the
  /// shape, e.g. a [VisemeSpan]'s cap for the unstressed *e* of *bitte*.
  double get maxLevel => _maxLevel;

  /// What the face shows: [level], capped by [maxLevel].
  double get opening => math.min(_level, _maxLevel);

  bool get held => _held;

  /// Whether a voice is about to speak ([expect]) and has not made a sound
  /// yet.
  bool get expected => _expected;
  bool _expected = false;

  /// Counts the calls of [expect] that started a wait, so a second wait is
  /// told from the first one still going on.
  int get expectSerial => _expectSerial;
  int _expectSerial = 0;

  /// A voice is about to speak: the mouth is its from now on, though no
  /// sound has come yet. A face that speaks with a mouth of its own shows it
  /// at once, closed, so whatever the mood would do with the mouth in the
  /// meantime (the hello's smile with teeth) isn't started and then cut off
  /// by the first word. It ends with the first shape, with [stop], or by
  /// itself if no sound comes ([MouthMixer]'s owner gives up after a
  /// second).
  void expect() {
    if (_expected) return;
    _expected = true;
    _expectSerial++;
    notifyListeners();
  }

  /// A new shape has no cap; use [set] to give it one.
  set viseme(TutorViseme value) {
    if (value == _viseme && _maxLevel == 1) return;
    _viseme = value;
    _maxLevel = 1;
    if (value != TutorViseme.rest) _expected = false;
    notifyListeners();
  }

  set level(double value) {
    final clamped = value.clamp(0.0, 1.0);
    if (clamped == _level) return;
    _level = clamped;
    notifyListeners();
  }

  /// Sets everything at once, notifying once. A [viseme] comes with its
  /// cap: [maxLevel], or none (1) when that's left out.
  void set({TutorViseme? viseme, double? level, bool? held, double? maxLevel}) {
    final v = viseme ?? _viseme;
    final l = (level ?? _level).clamp(0.0, 1.0);
    final h = held ?? _held;
    final m = (maxLevel ?? (viseme == null ? _maxLevel : 1.0)).clamp(0.0, 1.0);
    if (v == _viseme && l == _level && h == _held && m == _maxLevel) return;
    if (v != TutorViseme.rest) _expected = false;
    _viseme = v;
    _level = l;
    _held = h;
    _maxLevel = m;
    notifyListeners();
  }

  /// Follows a raw loudness sample (0–1, e.g. normalised RMS) taken [elapsed]
  /// after the previous one, with a fast attack and a slower release.
  void pushLoudness(double loudness, Duration elapsed) {
    final target = loudness.clamp(0.0, 1.0);
    final tau = target > _level ? attack : release;
    final dt = elapsed.inMicroseconds / tau.inMicroseconds;
    level = _level + (target - _level) * (1 - math.exp(-dt));
  }

  void stop() {
    ahead = null;
    aheadLips = null;
    final waiting = _expected;
    _expected = false;
    set(viseme: TutorViseme.rest, level: 0, held: false);
    // (`set` only tells when a shape or level changed)
    if (waiting) notifyListeners();
  }
}
