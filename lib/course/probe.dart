import '../topics/topic_models.dart';
import 'unit_clips.dart';

/// Probe (the course, phase 3): a unit's dialogue spoken with the tutor,
/// from recordings, offline and free. The tutor plays the partner (their
/// recorded lines, their face speaking them); the learner speaks their own
/// lines, each shown as a card with a speaker for its model, with as much
/// help as their level needs. A second round with less help is offered,
/// never required.
///
/// Pure rules here; the page is `ProbeScreen`.

/// How much of a learner's line its card shows.
enum ProbeHelp {
  /// The whole line, with its English (A0).
  withEnglish,

  /// The whole line (A1).
  whole,

  /// The line with its key words as gaps (A2, B1).
  gaps,

  /// Only the English, the German to say from memory (a second round's
  /// least help).
  englishOnly;

  /// The first round's help at [level].
  static ProbeHelp forLevel(TopicLevel level) => switch (level) {
    TopicLevel.a0 => withEnglish,
    TopicLevel.a1 => whole,
    _ => gaps,
  };

  /// A round with less help than this one; null: none less.
  ProbeHelp? get less => switch (this) {
    withEnglish => whole,
    whole => gaps,
    gaps => englishOnly,
    englishOnly => null,
  };
}

/// One line of the scene.
class ProbeLine {
  const ProbeLine({
    required this.id,
    required this.partner,
    required this.de,
    required this.en,
    this.clip,
    this.model,
    this.keyWords = const {},
  });

  final String id;

  /// The tutor's line (as the partner); false: the learner's.
  final bool partner;
  final String de, en;

  /// The partner's line in the tutor's own voice, with its frames (their
  /// face speaks it).
  final UnitClip? clip;

  /// The learner's line as a model to hear: the other tutor's voice where
  /// both recorded it, else the tutor's own.
  final UnitClip? model;

  /// Words of the line that are the unit's (lowercase): the gaps at
  /// [ProbeHelp.gaps].
  final Set<String> keyWords;

  /// The line as its card shows it at [help]: whole, or with its key words
  /// as gaps ("Ich hätte gern vier ___, bitte."); with [ProbeHelp.englishOnly]
  /// nothing of the German.
  String shownAt(ProbeHelp help) => switch (help) {
    ProbeHelp.withEnglish || ProbeHelp.whole => de,
    ProbeHelp.gaps => gapped(de, keyWords),
    ProbeHelp.englishOnly => '',
  };

  /// Whether its card shows the English at [help].
  bool englishAt(ProbeHelp help) =>
      help == ProbeHelp.withEnglish || help == ProbeHelp.englishOnly;

  static final _word = RegExp(r"[\p{L}\p{N}]+(?:['’][\p{L}]+)*", unicode: true);

  /// [text] with each word in [keys] as a gap of three underscores; at
  /// least one gap (the longest word) when none of [keys] is there.
  static String gapped(String text, Set<String> keys) {
    var hits = _word
        .allMatches(text)
        .where((m) => keys.contains(m.group(0)!.toLowerCase()))
        .toList();
    if (hits.isEmpty) {
      final words = _word.allMatches(text).toList();
      if (words.isEmpty) return text;
      words.sort((a, b) => b.group(0)!.length.compareTo(a.group(0)!.length));
      hits = [words.first];
    }
    final out = StringBuffer();
    var at = 0;
    for (final m in hits..sort((a, b) => a.start.compareTo(b.start))) {
      out
        ..write(text.substring(at, m.start))
        ..write('___');
      at = m.end;
    }
    out.write(text.substring(at));
    return out.toString();
  }
}

/// A unit's scene, ready to play: its lines with their recordings, who the
/// tutor plays, and the learner's help.
class ProbeScript {
  const ProbeScript({
    required this.topicId,
    required this.title,
    required this.role,
    required this.tutorId,
    required this.lines,
    required this.help,
  });

  /// The scene of [detail] for a learner whose tutor is [tutorId] (feminine:
  /// [feminine]); null where that tutor hasn't recorded every line (Probe
  /// isn't there for them: hidden, not broken).
  static ProbeScript? of(
    TopicDetail detail, {
    required String tutorId,
    required bool feminine,
    UnitClips? clips,
  }) {
    final topic = detail.topic;
    final mission = topic.course?.mission;
    final dialogue = detail.dialogue;
    if (mission == null || dialogue == null) return null;
    if (!topic.probeVoices.contains(tutorId)) return null;
    final all = clips ?? UnitClips.current;
    final keys = {
      for (final w in detail.words)
        for (final part in w.de.split(RegExp(r'\s+')))
          if (part.length > 2) part.toLowerCase(),
    };
    final lines = <ProbeLine>[];
    for (final line in dialogue.lines) {
      final id = line.id;
      if (id == null) return null;
      final key = UnitClips.lineKey(topic.id, id);
      lines.add(
        ProbeLine(
          id: id,
          partner: line.partner,
          de: line.said,
          en: line.saidEn,
          clip: line.partner ? all.of(tutorId, key) : null,
          model: line.partner
              ? null
              : all.line(topic.id, id, partner: false, tutor: tutorId),
          keyWords: keys,
        ),
      );
    }
    if (lines.any((l) => l.partner ? l.clip == null : l.model == null)) {
      return null;
    }
    return ProbeScript(
      topicId: topic.id,
      title: topic.titleDe,
      role: mission.role(feminine: feminine),
      tutorId: tutorId,
      lines: lines,
      help: ProbeHelp.forLevel(topic.level),
    );
  }

  final String topicId, title, role, tutorId;
  final List<ProbeLine> lines;

  /// The first round's help.
  final ProbeHelp help;

  /// "Emma als Verkäuferin" (the chip at the top of the scene).
  String chip(String tutorName) => '$tutorName als $role';
}

/// Where a scene is: its round, the line it is at, and what that line is
/// waiting for.
enum ProbeStep {
  /// The tutor says the partner's line.
  tutorSpeaks,

  /// The learner's line is up: the orb waits for them.
  yourTurn,

  /// The orb is listening.
  recording,

  /// Their take is in: hear it beside the model; "Passt" or "Nochmal".
  check,

  /// Every line is through.
  done,
}

/// A scene's run: pure state, moved on by the page.
class ProbeRun {
  ProbeRun(this.script) : help = script.help;

  final ProbeScript script;

  /// This round's help.
  ProbeHelp help;
  int round = 1;
  int index = 0;
  ProbeStep step = ProbeStep.tutorSpeaks;

  /// How many takes the learner made of the current line.
  int takes = 0;

  ProbeLine? get line =>
      index < script.lines.length ? script.lines[index] : null;

  /// What the tutor said just before the learner's line: shown over it, to
  /// hear once more; null where the learner begins, or the line is the
  /// tutor's.
  ProbeLine? get before {
    final now = line;
    if (now == null || now.partner || index == 0) return null;
    final last = script.lines[index - 1];
    return last.partner ? last : null;
  }

  /// Starts at the first line.
  void begin() {
    index = 0;
    takes = 0;
    step = _stepFor(line);
  }

  ProbeStep _stepFor(ProbeLine? l) => l == null
      ? ProbeStep.done
      : l.partner
      ? ProbeStep.tutorSpeaks
      : ProbeStep.yourTurn;

  /// The tutor has said their line, or the learner's take passed ("Passt"):
  /// the next line.
  void next() {
    index++;
    takes = 0;
    step = _stepFor(line);
  }

  void recording() => step = ProbeStep.recording;

  /// A take is in.
  void took() {
    takes++;
    step = ProbeStep.check;
  }

  /// "Nochmal": the same line, again.
  void again() => step = ProbeStep.yourTurn;

  /// Whether a round with less help can follow (offered at [ProbeStep.done]).
  bool get canGoLess => help.less != null;

  /// A second round, with less help.
  void lessHelp() {
    help = help.less ?? help;
    round++;
    begin();
  }
}
