import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/learner/learner_patch.dart';

/// A `/v1/me` as the backend answers it (`app/api/routes/me.py`).
Map<String, dynamic> me({
  String level = 'A2',
  Map<String, Object?> preferences = const {'address': 'sie'},
  bool onboarded = true,
}) => {
  'id': 'mia',
  'level': level,
  'native_language': 'sq',
  'topics': ['music'],
  'daily_goal_minutes': 15,
  'onboarded': onboarded,
  'preferences': preferences,
  'automatic': LearnerPatch.automaticFor({
    'level': level,
    'native_language': 'sq',
    'preferences': preferences,
  }),
};

/// The profile's rules on the phone (formerly LearnerCopy's): the same as
/// the backend's, so a change shows as it will be kept.
void main() {
  test('"Automatisch" as the backend works it out', () {
    // Every level, native language and style was checked against the
    // backend's `Learner.automatic_preferences` (200 cases); these are its
    // branches.
    expect(LearnerPatch.automaticFor({}), {
      'speaking_pace': 'slow',
      'explanations_in': 'en',
      'explanation_amount': 'often',
      'corrections': 'light',
      'address': 'du',
    });
    expect(
      LearnerPatch.automaticFor({'level': 'B1', 'native_language': 'de'}),
      {
        'speaking_pace': 'normal',
        'explanations_in': 'en',
        'explanation_amount': 'when_stuck',
        'corrections': 'normal',
        'address': 'du',
      },
    );
    expect(
      LearnerPatch.automaticFor({'level': 'C2', 'native_language': 'sq'}),
      {
        'speaking_pace': 'natural',
        'explanations_in': 'sq',
        'explanation_amount': 'german_only',
        'corrections': 'thorough',
        'address': 'du',
      },
    );
    expect(
      LearnerPatch.automaticFor({
        'level': 'B2',
        'preferences': {
          'learning_styles': ['gentle_corrections'],
        },
      })['corrections'],
      'normal',
    );
  });

  test('a patch applies as the backend applies it', () {
    final applied = LearnerPatch.applyPatch(me(), {
      'level': 'B1',
      'preferences': {'address': null, 'speaking_pace': 'natural'},
      'onboarded': true,
    });
    expect(applied['level'], 'B1');
    expect(applied['preferences'], {'speaking_pace': 'natural'});
    expect(applied['topics'], ['music']);
  });

  test('patches merge into one, the later deciding, nulls kept', () {
    expect(
      LearnerPatch.mergePatch(
        {
          'topics': ['a'],
          'preferences': {'address': 'du', 'corrections': 'light'},
        },
        {
          'preferences': {'address': null},
          'daily_goal_minutes': 5,
        },
      ),
      {
        'topics': ['a'],
        'preferences': {'address': null, 'corrections': 'light'},
        'daily_goal_minutes': 5,
      },
    );
  });

  test('the backend\'s answer with the changes still waiting laid over it', () {
    expect(LearnerPatch.withChanges(null, const []), isNull);
    expect(LearnerPatch.withChanges(const {}, const []), isNull);
    final base = me();
    expect(identical(LearnerPatch.withChanges(base, const []), base), isTrue);
    final changed = LearnerPatch.withChanges(base, [
      {'level': 'B2'},
      {
        'preferences': {'address': null},
      },
    ])!;
    expect(changed['level'], 'B2');
    expect(changed['preferences'], isEmpty);
    // Worked out again: the level changed.
    expect((changed['automatic'] as Map)['speaking_pace'], 'natural');
    expect(base['level'], 'A2', reason: 'the answer itself is left alone');
    // Changes alone (nothing from the backend yet) still make a profile.
    final alone = LearnerPatch.withChanges(null, [
      {'level': 'A1'},
    ])!;
    expect(alone['onboarded'], isFalse);
    expect((alone['automatic'] as Map)['corrections'], 'light');
  });
}
