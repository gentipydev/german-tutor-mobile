// How far a pattern is from "Geschafft" (2026-12-21): at A0 to A2 it takes
// correct uses on several days, and the card says what is still missing; a
// pattern the backend sends without it (B1 and above, an older backend)
// shows the conversations in a row, as before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/pieces/pieces.dart';
import 'package:german_tutor_mobile/widgets/notebook/practice_section.dart';

import '../topics/topic_harness.dart';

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

  testWidgets('the card shows a dot for each day, and what is left', (
    tester,
  ) async {
    Future<void> card(PracticePattern pattern) => show(
      tester,
      Material(
        child: PracticeCard(pattern: pattern, help: true, onOpened: (_, _) {}),
      ),
    );
    await card(read(mastery(days: 2)));
    expect(find.text('noch an einem Tag richtig benutzen'), findsOneWidget);
    expect(find.text('Use it right on one more day'), findsOneWidget);
    expect(find.textContaining('bis Geschafft'), findsNothing);
    // As before for a pattern without it.
    await card(read(null));
    expect(find.text('noch 1 Gespräch bis Geschafft'), findsOneWidget);
    expect(find.text('1 more conversation to Mastered'), findsOneWidget);
  });
}
