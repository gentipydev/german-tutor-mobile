import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../learner/learner_patch.dart';
import '../learner/learner_profile.dart';
import '../learner/voice_consent.dart';

/// What the settings page sets on the backend (`PATCH /v1/me`, the
/// backend's `LearnerPatch` and `Preferences` in
/// `app/learners/schemas.py`): five of the learner's preferences, whether
/// their voice may go to OpenAI, their level, their daily goal and their
/// interests. Each saves on its own, at once.
///
/// The theme isn't one: it belongs to the device, not to the learner.
enum Setting {
  /// How fast the tutor speaks: a [SpeakingPace]'s wire, or null (automatic).
  pace(preference: 'speaking_pace'),

  /// Informal or formal German: an [Address]'s wire, or null (automatic).
  address(preference: 'address'),

  /// The language explanations are given in: an ISO code, or null
  /// (automatic: their native language, else English).
  explanationsIn(preference: 'explanations_in'),

  /// How much is explained: an [ExplanationAmount]'s wire, or null.
  explanationAmount(preference: 'explanation_amount'),

  /// How corrections are given: a [Corrections]' wire, or null.
  corrections(preference: 'corrections'),

  /// Whether their voice may go to OpenAI in a conversation: a bool, or null
  /// while they haven't been asked ([VoiceConsent]).
  voice(preference: 'voice_consent'),

  /// Their level (a [CefrLevel]'s wire): set by hand at any time (the
  /// course, 2026-12-17), so a learner who moved up can move back. Never
  /// null.
  level(field: 'level'),

  /// Minutes a day (an int), or null: no fixed goal.
  dailyGoal(field: 'daily_goal_minutes'),

  /// Their native language: an ISO code, or null (not given).
  nativeLanguage(field: 'native_language'),

  /// The exam they prepare for: a [TargetExam]'s wire, or null (none).
  exam(field: 'exam'),

  /// The exam's day ("2027-02-15"), or null (not known).
  examDate(field: 'target_date'),

  /// What they are interested in: the backend's topics, a list of strings.
  topics(field: 'topics');

  const Setting({this.preference, this.field});

  /// Its key under `preferences`, for one of those.
  final String? preference;

  /// Its own key on the learner, for the rest.
  final String? field;

  /// Whether it can be left to the tutor ("Automatisch": null).
  bool get automatic => preference != null && this != voice;

  /// The body of `PATCH /v1/me` that saves [value]; null resets one of the
  /// preferences to automatic.
  Map<String, Object?> patch(Object? value) => switch (preference) {
    final key? => {
      'preferences': {
        key: this == voice ? VoiceConsent.said(given: value == true) : value,
      },
    },
    null when this == Setting.exam => TargetExam.patch(value),
    null => {field!: value},
  };

  /// Its value in a `/v1/me` answer ([json]); null if it isn't there.
  Object? readFrom(Map<String, dynamic> json) {
    final Object? raw;
    if (preference case final key?) {
      final preferences = json['preferences'];
      raw = preferences is Map ? preferences[key] : null;
    } else {
      raw = json[field];
    }
    return switch (this) {
      Setting.dailyGoal => raw is num ? raw.toInt() : null,
      Setting.voice => VoiceConsent.read(raw)?.allows,
      Setting.topics => [
        if (raw is List)
          for (final topic in raw)
            if (topic is String && topic.isNotEmpty) topic,
      ],
      _ => raw is String && raw.isNotEmpty ? raw : null,
    };
  }
}

/// One choice for a setting: [wire] is the backend's value, [label] the
/// chip's German, [english] the same for a beginner.
abstract interface class SettingChoice {
  String get wire;
  String get label;
  String get english;
}

/// How fast the tutor speaks (the backend's `Pace`).
enum SpeakingPace implements SettingChoice {
  slow('slow', 'Langsam', 'Slow'),
  normal('normal', 'Normal', 'Normal'),
  natural('natural', 'Natürlich', 'Natural');

  const SpeakingPace(this.wire, this.label, this.english);

  @override
  final String wire, label, english;
}

/// Informal or formal German (the backend's `Address`). Named, never
/// quoted: the app's words never use either form themselves.
enum Address implements SettingChoice {
  informal('du', 'Informell', 'Informal'),
  formal('sie', 'Formell', 'Formal');

  const Address(this.wire, this.label, this.english);

  @override
  final String wire, label, english;
}

/// How much the tutor explains in the learner's language (the backend's
/// `ExplanationAmount`), from the most to none.
enum ExplanationAmount implements SettingChoice {
  often('often', 'Oft', 'Often'),
  whenStuck('when_stuck', 'Bei Bedarf', 'When needed'),
  germanOnly('german_only', 'Nur Deutsch', 'German only');

  const ExplanationAmount(this.wire, this.label, this.english);

  @override
  final String wire, label, english;
}

/// How the tutor corrects (the backend's `Corrections`), from the gentlest.
enum Corrections implements SettingChoice {
  light('light', 'Sanft', 'Gentle'),
  normal('normal', 'Normal', 'Normal'),
  thorough('thorough', 'Gründlich', 'Thorough');

  const Corrections(this.wire, this.label, this.english);

  @override
  final String wire, label, english;
}

/// A language to explain in: its [code] (ISO 639, the backend's
/// `explanations_in`), its name in itself ([own], on its chip: a learner
/// finds their language by it), in German and in English.
@immutable
class ExplanationLanguage {
  const ExplanationLanguage(this.code, this.own, this.german, this.english);

  final String code, own, german, english;

  /// For screen readers, in its own voice.
  Locale get locale => Locale(code);

  /// The ones offered: English first (the backend's own default), then the
  /// languages many learners of German speak, by their names in German.
  static const offered = [
    ExplanationLanguage('en', 'English', 'Englisch', 'English'),
    ExplanationLanguage('sq', 'Shqip', 'Albanisch', 'Albanian'),
    ExplanationLanguage('ar', 'العربية', 'Arabisch', 'Arabic'),
    ExplanationLanguage('fr', 'Français', 'Französisch', 'French'),
    ExplanationLanguage('it', 'Italiano', 'Italienisch', 'Italian'),
    ExplanationLanguage(
      'fa',
      'فارسی / دری',
      'Persisch / Dari',
      'Persian / Dari',
    ),
    ExplanationLanguage('pl', 'Polski', 'Polnisch', 'Polish'),
    ExplanationLanguage('pt', 'Português', 'Portugiesisch', 'Portuguese'),
    ExplanationLanguage('ro', 'Română', 'Rumänisch', 'Romanian'),
    ExplanationLanguage('ru', 'Русский', 'Russisch', 'Russian'),
    ExplanationLanguage('es', 'Español', 'Spanisch', 'Spanish'),
    ExplanationLanguage('tr', 'Türkçe', 'Türkisch', 'Turkish'),
    ExplanationLanguage('uk', 'Українська', 'Ukrainisch', 'Ukrainian'),
  ];

  /// The language with [code]: one offered, or one the backend keeps that
  /// isn't (a native language), named by its code.
  static ExplanationLanguage of(String code) {
    for (final language in offered) {
      if (language.code == code) return language;
    }
    final name = code.toUpperCase();
    return ExplanationLanguage(code, name, name, name);
  }

  @override
  bool operator ==(Object other) =>
      other is ExplanationLanguage && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

/// Something to talk about: [wire] is the backend's topic, English so the
/// tutor's prompt reads it as it is ("food_and_cooking" reads "food and
/// cooking"); [label] the chip's German, [english] for a beginner.
enum Interest implements SettingChoice {
  food('food_and_cooking', 'Essen & Kochen', 'Food & cooking'),
  travel('travel', 'Reisen', 'Travel'),
  music('music', 'Musik', 'Music'),
  film('film_and_tv', 'Filme & Serien', 'Film & TV'),
  sport('sport', 'Sport', 'Sport'),
  books('books', 'Bücher', 'Books'),
  nature('nature', 'Natur', 'Nature'),
  animals('animals', 'Tiere', 'Animals'),
  technology('technology', 'Technik', 'Technology'),
  art('art', 'Kunst', 'Art'),
  history('history', 'Geschichte', 'History'),
  games('games', 'Spiele', 'Games'),
  fashion('fashion', 'Mode', 'Fashion'),
  health('health', 'Gesundheit', 'Health');

  const Interest(this.wire, this.label, this.english);

  @override
  final String wire, label, english;

  static Interest? byWire(String wire) {
    for (final interest in values) {
      if (interest.wire == wire) return interest;
    }
    return null;
  }

  /// The most the backend keeps (`LearnerPatch.topics`).
  static const most = 15;
}

/// The daily goal's steps, in minutes.
const dailyGoalSteps = [5, 10, 15, 20, 30];

/// The learner's settings as the backend keeps them, and what each
/// preference means on automatic for them now ([automatic]: the backend's
/// `automatic`, resolved from their level as the tutor's prompt resolves
/// it).
@immutable
class LearnerSettings {
  LearnerSettings({
    this.level,
    Map<Setting, Object?> values = const {},
    Map<Setting, String> automatic = const {},
    List<String> styles = const [],
  }) : values = Map.unmodifiable(values),
       automatic = Map.unmodifiable(automatic),
       styles = List.unmodifiable(styles);

  /// A `/v1/me` answer, read leniently: what's missing or odd is left out.
  factory LearnerSettings.fromJson(Map<String, dynamic> json) {
    final preferences = json['preferences'];
    final styles = preferences is Map ? preferences['learning_styles'] : null;
    return LearnerSettings(
      level: CefrLevel.fromWire(json['level']),
      values: {for (final s in Setting.values) s: s.readFrom(json)},
      automatic: _automaticIn(json['automatic']),
      styles: [
        if (styles is List)
          for (final style in styles)
            if (style is String) style,
      ],
    );
  }

  static Map<Setting, String> _automaticIn(Object? auto) => {
    if (auto is Map)
      for (final s in Setting.values)
        if (s.preference case final key?)
          if (auto[key] case final String wire when wire.isNotEmpty) s: wire,
  };

  /// Their level, for the English help (A0 and A1); null if unknown.
  final CefrLevel? level;

  /// Each setting's value, as [Setting] describes it.
  final Map<Setting, Object?> values;

  /// What each preference means on automatic now, as a wire value; one the
  /// backend didn't say is missing.
  final Map<Setting, String> automatic;

  /// How they like to learn (a [LearningStyle]'s wire each). No row of the
  /// page's, but what is automatic goes by it, too.
  final List<String> styles;

  /// [automatic] as it would be at [level], everything else as it is.
  Map<Setting, String> automaticAt(CefrLevel level) => _automaticIn(
    LearnerPatch.automaticFor({
      'level': level.wire,
      'native_language': values[Setting.nativeLanguage],
      'preferences': {'learning_styles': styles},
    }),
  );

  /// The English help lines show: A0 and A1, as in the notebook.
  bool get help => level == CefrLevel.a0 || level == CefrLevel.a1;

  Object? operator [](Setting setting) => values[setting];

  List<String> get topics =>
      (values[Setting.topics] as List<String>?) ?? const [];

  /// The exam's day; null: none given.
  DateTime? get examDate =>
      DateTime.tryParse('${values[Setting.examDate] ?? ''}');

  int? get dailyGoal => values[Setting.dailyGoal] as int?;

  /// The same, with [setting] at [value].
  LearnerSettings withValue(Setting setting, Object? value) => LearnerSettings(
    // (Their level is one of the settings: the English help follows it.)
    level: setting == Setting.level
        ? CefrLevel.fromWire(value) ?? level
        : level,
    values: {...values, setting: value},
    automatic: automatic,
    styles: styles,
  );

  /// The same, with the level and the automatic values from [other].
  LearnerSettings withAutomaticOf(LearnerSettings other) => LearnerSettings(
    level: other.level ?? level,
    values: values,
    automatic: other.automatic.isEmpty ? automatic : other.automatic,
    styles: other.styles,
  );

  @override
  bool operator ==(Object other) =>
      other is LearnerSettings &&
      other.level == level &&
      mapEquals(other.automatic, automatic) &&
      listEquals(other.styles, styles) &&
      Setting.values.every((s) => sameValue(other[s], this[s]));

  @override
  int get hashCode => Object.hash(
    level,
    Object.hashAll(styles),
    Object.hashAll(automatic.entries.map((e) => Object.hash(e.key, e.value))),
    Object.hashAll(
      Setting.values.map(
        (s) => switch (this[s]) {
          final List<Object?> list => Object.hashAll(list),
          final other => other,
        },
      ),
    ),
  );

  /// Whether two values of a setting are the same (lists by their items).
  static bool sameValue(Object? a, Object? b) =>
      a is List && b is List ? listEquals(a, b) : a == b;

  @override
  String toString() => 'LearnerSettings($level, $values, auto $automatic)';
}
