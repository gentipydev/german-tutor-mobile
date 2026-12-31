import '../learner/learner_profile.dart';
import 'level_change.dart';
import 'level_offer.dart';

/// One thing on the screen, in German, with its English.
typedef Both = ({String de, String en});

/// Every word about another level: the question in the settings, and the card
/// that suggests one. German and English side by side, for the other help
/// languages to come. The English shows at every level (whoever set one that
/// is too high can't read the German), and nothing here says du or Sie.
abstract final class LevelWords {
  static Both title(LevelChange change) => (
    de: 'Von ${change.from.code} zu ${change.to.code}',
    en: 'From ${change.from.code} to ${change.to.code}',
  );

  /// What changes, at most [LevelChange.most] lines, then that nothing is
  /// lost. [tutor]: the name of the learner's.
  static List<Both> lines(LevelChange change, String tutor) => [
    for (final effect in change.said) _line(effect, change, tutor),
    kept,
  ];

  static const Both kept = (
    de: 'Alles Gelernte bleibt gespeichert. Zurück geht es jederzeit.',
    en: 'Everything learned is saved. You can go back at any time.',
  );

  static Both switchTo(CefrLevel level) =>
      (de: 'Zu ${level.code} wechseln', en: 'Switch to ${level.code}');
  static Both stayAt(CefrLevel level) =>
      (de: 'Bei ${level.code} bleiben', en: 'Stay at ${level.code}');

  /// The card that suggests another level: what it asks, and why.
  static Both asks(LevelOffer offer) {
    final to = offer.to.code;
    return switch (offer.kind) {
      LevelStep.up => (de: 'Wie wäre es mit $to?', en: 'How about $to?'),
      LevelStep.down => (de: 'Erst noch einmal $to?', en: '$to first?'),
      LevelStep.back => (de: 'Zurück zu $to?', en: 'Back to $to?'),
    };
  }

  static Both why(LevelOffer offer) {
    final now = offer.level.code, to = offer.to.code;
    return switch (offer.kind) {
      LevelStep.up => (
        de: 'Die letzten Gespräche klangen schon nach $to.',
        en: 'The last conversations already sounded like $to.',
      ),
      LevelStep.down => (
        de:
            'Die letzten Gespräche auf $now waren noch anstrengend. '
            'Mit $to wird es leichter.',
        en:
            'The last conversations at $now were still hard work. '
            '$to will be easier.',
      ),
      LevelStep.back => (
        de:
            '$now ist gerade noch schwer. Das ist normal, '
            'und $now läuft nicht weg.',
        en:
            '$now is still hard right now. That is normal, '
            "and $now isn't going anywhere.",
      ),
    };
  }

  /// Its two answers.
  static Both yes(LevelOffer offer) {
    final to = offer.to.code;
    return switch (offer.kind) {
      LevelStep.up => (de: '$to ausprobieren', en: 'Try $to'),
      LevelStep.down => switchTo(offer.to),
      LevelStep.back => (de: 'Zurück zu $to', en: 'Back to $to'),
    };
  }

  static Both no(LevelOffer offer) => stayAt(offer.level);

  static Both _line(LevelEffect effect, LevelChange change, String tutor) =>
      switch (effect) {
        LevelEffect.courseEnds => _courseEnds(change),
        LevelEffect.courseComes => (
          de: 'Dazu kommt der Kurs mit „Heute“ und „Grammatik“.',
          en: 'The course comes with it, with “Heute” and “Grammatik”.',
        ),
        LevelEffect.englishGoes => (
          de: 'Die englischen Zeilen unter dem Deutschen verschwinden.',
          en: 'The English lines under the German go away.',
        ),
        LevelEffect.englishComes => (
          de: 'Unter dem Deutschen steht dann auch Englisch.',
          en: 'There will be English under the German.',
        ),
        LevelEffect.topics => (
          de: 'Unter „Themen“ stehen dann die Themen für ${change.to.code}.',
          en: '“Themen” then shows the topics for ${change.to.code}.',
        ),
        LevelEffect.faster => (
          de: '$tutor spricht etwas schneller.',
          en: '$tutor speaks a little faster.',
        ),
        LevelEffect.slower => (
          de: '$tutor spricht langsamer.',
          en: '$tutor speaks more slowly.',
        ),
        LevelEffect.moreGerman => (
          de: '$tutor erklärt mehr auf Deutsch.',
          en: '$tutor explains more in German.',
        ),
        LevelEffect.lessGerman => (
          de: '$tutor erklärt weniger auf Deutsch.',
          en: '$tutor explains less in German.',
        ),
        LevelEffect.correctsMore => (
          de: '$tutor korrigiert öfter.',
          en: '$tutor corrects more often.',
        ),
        LevelEffect.correctsLess => (
          de: '$tutor korrigiert seltener.',
          en: '$tutor corrects less often.',
        ),
        LevelEffect.sheetOff => (
          de: 'Der Spickzettel im Gespräch ist dann aus.',
          en: 'The cheat sheet in a conversation is then off.',
        ),
        LevelEffect.sheetOn => (
          de: 'Der Spickzettel im Gespräch ist dann an.',
          en: 'The cheat sheet in a conversation is then on.',
        ),
      };

  static Both _courseEnds(LevelChange change) {
    const Both goes = (
      de: '„Heute“, „Grammatik“ und der Stufen-Check fallen weg.',
      en: '“Heute”, “Grammatik” and the level check go away.',
    );
    // (Below its levels the reason would be another one.)
    final last = change.courseUpTo;
    if (last == null || change.to.index < last.index) return goes;
    return (
      de: 'Den Kurs gibt es bisher nur bis ${last.code}. ${goes.de}',
      en: 'So far the course ends at ${last.code}. ${goes.en}',
    );
  }
}
