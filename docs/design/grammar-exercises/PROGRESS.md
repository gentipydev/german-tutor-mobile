# Grammar exercises: progress

Branch `feature/grammar-exercise-polish`, from `bf59261`. The brief is
`grammar_exercises_prompt.md` in the folder above the repos; decisions and their
reasons are in `DECISIONS.md`.

## Done

- Branch made from a clean tree (28 Dec 2026).
- Baseline of `bf59261`: `flutter analyze` finds nothing; the full suite has
  7,707 tests passed, 3 skipped, 0 failed (250 files). So no failure is older
  than this branch.
- The exercise lab: `flutter run -t lib/main_exercise_lab.dart`. The 17 kinds
  moved from the tests to `lib/lab/exercise_kinds.dart`; tests and lab share them.
- "Before" pictures: 17 kinds × open, right, wrong, "Weiß nicht" × 8 looks.
- **F0**: the phone's voice is out of the grammar exercises, with the speaker, the
  switch, the mark that followed the spoken word and the room they took. Full
  suite: 7,717 passed, 3 skipped, 0 failed. No golden changed but the three that
  showed the voice; those are gone.

## Next

- Phase 1 (`research.md`), Phase 2 (`plan.md`), Phase 3 (the slices).

## Open

- Where the phone's voice is still used, on purpose: the vocabulary cards
  (`lib/widgets/topics/word_cards.dart`), "Say again"
  (`lib/screens/say_again_screen.dart`), the appointments
  (`lib/appointments/appointments_page.dart`).
