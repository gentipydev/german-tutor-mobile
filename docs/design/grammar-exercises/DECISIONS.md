# Grammar exercises: decisions

Each one in two or three lines: what, why, and what was rejected.

## Phase 0

- **The lab shares its 17 kinds with the tests** (`lib/lab/exercise_kinds.dart`).
  So a picture in the lab and a golden are the same exercise. Rejected: a second
  list in the lab, which would drift.
- **The lab has a hand of its own** (`lib/lab/lab_hand.dart`) that answers with
  real touches: right, wrong, "Weiß nicht", tapped or carried. So a recording
  before and after a change shows the same thing. Rejected: only Marionette, which
  can't hold a drag or repeat a round to the millisecond.
- **Slow motion slows the timers down, too** (a zone in `main_exercise_lab.dart`).
  `timeDilation` alone slows only what is drawn, and the steps would fall apart.
- **The lab is silent.** Even the tutor's recordings aren't played there.

## F0: no voice but the tutor's

- **`CornerButton` lives in `answer_parts.dart` now**, beside the other small
  parts of the grammar pages; the stage's EN button is its only user left.
- **The saved setting is cleared by a list of old settings**
  (`lib/data/old_settings.dart`), read once at every start and cheap when there is
  nothing to clear. Rejected: a one-time flag, which would be one more setting to
  keep for ever.
- **Tests deleted, because they covered only the voice:** `read_aloud_test.dart`
  (in `test/grammar/` and `test/course/`), `said_sentence_test.dart` and their
  three pictures; in `unit_sound_test.dart` the one test of the spoken word's
  mark, in `rule_scene_view_test.dart` the two of the stage's speaker.
- **Held instead by `test/exercise/no_phone_voice_test.dart`:** with a voice at
  hand all 17 kinds, a round, its end and a rule's stage stay silent, they go on by
  themselves to the frame as on a phone without a voice, and the source can't
  reach `UnitSound.say`. The delivery tests also expect silence now, for every rule
  at every stage.
