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
