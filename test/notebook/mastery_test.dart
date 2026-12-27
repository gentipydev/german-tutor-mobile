// How far a pattern is from "Geschafft" (2026-12-21): at A0 to A2 it takes
// correct uses on several days, and its row says what is still missing; a
// pattern the backend sends without it (B1 and above, an older backend)
// shows the conversations in a row, as before.
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/widgets/notebook/pages/practice_page.dart';

PracticePattern read(Map<String, dynamic>? mastery, {int clean = 2}) =>
    PracticePattern.fromJson({
      'key': 'case.accusative',
      'label_de': 'Akkusativ',
      'status': 'improving',
      'clean_sessions': clean,
      'last_seen_at': '2026-12-17T10:00:00Z',
      'mastery': ?mastery,
    });

Map<String, dynamic> mastery({
  int days = 1,
  int uses = 2,
  bool spoken = false,
  bool practised = true,
}) => {
  'days': days,
  'days_needed': 3,
  'uses': uses,
  'uses_needed': 6,
  'spoken': spoken,
  'practised': practised,
};

void main() {
  test('the app says that it follows the grammar path', () {
    expect(Pieces.header.split(','), contains('grammar_path@1'));
  });

  test('what is missing is read, and a card without it has none', () {
    final read_ = read(mastery()).mastery!;
    expect((read_.days, read_.daysNeeded), (1, 3));
    expect((read_.uses, read_.usesNeeded), (2, 6));
    expect(read_.spoken, isFalse);
    expect(read(null).mastery, isNull);
    // Nonsense is nothing, not a crash.
    expect(read({'days': 'many'}).mastery, isNull);
  });

  test('it says the days still missing, then the uses', () {
    String de(Map<String, dynamic> m) => read(m).mastery!.left.de;
    expect(de(mastery(days: 1)), 'noch an 2 Tagen richtig benutzen');
    expect(de(mastery(days: 2)), 'noch an einem Tag richtig benutzen');
    expect(de(mastery(days: 3, uses: 4)), 'noch ein paarmal richtig benutzen');
    for (final days in [1, 2, 3]) {
      final left = read(mastery(days: days)).mastery!.left;
      expect(left.en, isNotEmpty);
      // (The notebook speaks of the pattern, never to the learner.)
      expect(left.de, isNot(matches(RegExp(r'\b(du|dein\w*|Sie|Ihr\w*)\b'))));
    }
  });

  test('spoken well and not practised: the rule is what is left', () {
    final left = read(mastery(days: 3, uses: 6, spoken: true, practised: false))
        .mastery!
        .left;
    expect(left.de, 'beim Sprechen klappt es, jetzt noch die Regel üben');
    expect(left.en, isNotEmpty);
    // Speaking comes first while it is missing.
    expect(
      read(mastery(days: 1, practised: false)).mastery!.left.de,
      'noch an 2 Tagen richtig benutzen',
    );
  });

  test('its row in the notebook says what is left, and its ring how far', () {
    expect(PracticePage.leftOf(read(mastery(days: 2))), (
      de: 'Noch an einem Tag richtig benutzen',
      en: 'Use it right on one more day',
    ));
    // Both count, the days and the uses.
    expect(read(mastery(days: 2)).share, closeTo((2 / 3 + 2 / 6) / 2, 0.001));
    // As before for a pattern without it.
    expect(PracticePage.leftOf(read(null)), (
      de: 'Noch 1 Gespräch bis geschafft',
      en: '1 more conversation until mastered',
    ));
    expect(read(null).share, closeTo(2 / 3, 0.001));
  });
}
