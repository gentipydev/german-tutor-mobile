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

- **Phase 1** (`research.md`) and **Phase 2** (`plan.md`: the measured problems, the
  design of each slice, the motion table).
- **Slice 1, F4 + F7 + F1 + F2 + F3**: the paper is one sheet that holds the
  sentence, the verdict and the rule (`exercise_page.dart`); a verdict with a word,
  a shape and a colour on every page (`verdict.dart`); edges by one rule
  (`exerciseLook`, `LookEdge`); the page goes on to the rule by itself where it
  doesn't fit (`rule_in_sight_test.dart`: 17 kinds, 8 looks, right and wrong).
- **Slice 2, F6**: the loose word of the Satzbahn is a pill like any other.
- Tests of both: analyzer clean; `test/exercise` 583 passed; `test/grammar`,
  `topics`, `review`, `pieces`, `course`, `screens` 5,152 passed. 150 pictures
  changed as meant; each was looked at beside its old one before it was redrawn.
- **Second pass over the motion of both**, from films of all kinds: 1.6 s whatever the
  answer, what is written lands in its sentence, the task never grows as an answer lands,
  nothing said stands outside the sheet. New tests `time_to_sentence_test`,
  `written_lands_test`. Seven folders (exercise, grammar, topics, review, pieces, course,
  screens): 5,758 passed.
  (Two pictures of the last commit, `round2_choice_*`, showed the old look and failed
  there: overlooked when its pictures were redrawn. They are right since this one.)

- **Both once more on the simulator**: a quick double tap on an answer counts once; right,
  wrong and the swipe looked at there. "Weiß nicht", a right loose word and less motion were
  looked at in exact films from the tests, not on the simulator.
- **Slice 3, F5**: a gesture shows itself once (`shows_once.dart`): the thread of "Warum?",
  the loose word, the parts of a word, the deck, the endings. 42 new tests
  (`shows_once_test.dart`). The seven folders: 5,799 passed, one picture changed as meant
  (`why_open`: its ring is bigger). Recorded on the simulator in two rounds: light, then
  dark with large text and with less motion.

- **Slice 4, F10a**: the page turn is one movement (`page_turn.dart`). Recorded on the
  simulator in two rounds (right, then with misses), and in exact films light, dark and at
  320×568 with large text. 3 new tests; one picture changed as meant (`round_turn_light`).

- **Slice 5, F10b**: the round's end in one glance (`round_end.dart`), and the paper that stays
  on the way in from a rule's card (`same_paper.dart`). Recorded on the simulator in two
  rounds (light, all right; dark, with misses) and with less motion; a double tap on "Üben"
  tried there; in exact films also 320×568 with large text, there and back. 12 new tests;
  four pictures changed as meant, two new ones.

- **Slice 6, finger-wide**: ä ö ü ß take 48 × 48 pt on every phone, no answer is narrower than
  that, and in Wortbau a part can be taken right where it is wrong. Tried on the simulator.
  Seven folders: 5,811 passed, five pictures changed as meant. Seen there: on the writing page
  "Weiß nicht" and "Prüfen" lay over each other while one took the other's place; the one is
  gone now before the other can be read. Two new tests; each fails without its change.

- **Slice 7, F8, one time for one thing**: every time in the exercises is in a table in
  `plan.md`; seven meanings that had several times or names have one. Looked at in exact films
  of the endings, the changed sentence, Wortbau, the table and the deck, and two of them
  recorded on the simulator. Seven folders: 5,816 passed; the one that failed held the old
  0.3 s at the deck's door and holds 0.26 s now. No picture changed.
- **Slice 8, F9, frame times**: `integration_test/exercise_frames_test.dart` with its driver;
  two runs on the simulator (debug: they prove the test, not the smoothness). The lab's hand
  can throw a card now, 34 new tests hold that it can carry every kind.
- **Phase 4, screen reader**: all 17 kinds read as VoiceOver would meet them, three flaws put
  right, `spoken_test.dart` holds the result.

- **Phase 4, the reviews**: the blind test got all 320 of 320. The critique's ten points and
  the code review's 32 findings are worked off, each checked first; what was kept as it is, and
  why, is in `DECISIONS.md`. What a learner sees of it: "Noch nicht ganz"; words in the air pass
  clear of those that stay; at the second try in writing nothing leaps (the sentence fell by up to
  181 pt in one frame); with less motion a wrong answer stands 0.7 s with its verdict; a second tap
  on "Weiß nicht" doesn't leave the answer out; a sorted word turns in 520 ms everywhere; a missed
  noun keeps the colour of its article; the reason says "bei dir"; a change only offers words that
  can still be the answer; after a miss what decides shows itself before the word changes; a closed
  row at the round's end says which words were sorted.
- **Found on the way**: said aloud, the finished sentence stays until it is judged; and with the
  largest text on the smallest phone 49 of 923 real sentences to say ran into their rule (older
  than this branch). Every test that looks for the rule looks for that, too. Then all 6,831 pages
  that the real exercises make were measured once while open, on two phones at 1.0 and 1.6: nothing
  stands on anything else.
- **The last look, frame by frame**, found flaws in motion that no picture shows, some older than
  this branch: words read through each other as the deck comes in; Wortbau's sheet behind the word
  being built; words that leapt on a scrolled page; the paper that was there in one frame where the
  answers had stood; a sheet that nearly stood still each time more was said; a carried word cut at
  the window's edge. Each has a test that fails without its fix: `reads_clear_test`, `no_leap_test`,
  `same_frame_test`, `onto_paper_test`, `sheet_goes_down_test`, `stays_in_window_test`,
  `edge_fade_test`. They go through the kinds, right, wrong and "Weiß nicht", on both phones.
- **The final check** (29 December, on `7b7abb4`; after it only these documents changed): analyzer
  clean; full suite 8,334 passed, 3 skipped, 0 failed (264 files); put together on trial with `main`
  (`306fc75`) no conflict, analyzer clean, 8,641 passed, 3 skipped, 0 failed; 544 pictures of 17
  kinds, 4 states and 8 looks, nothing overflows and every rule is in sight; the blind test once
  more on these pictures, 160 of 160; the frame timing test runs through on the simulator.

## Open

- Only on a phone: a pass with VoiceOver, the frame timings (the command is in `REPORT.md`; the
  iPhone couldn't be reached), a real thumb. And Android was not looked at.
- Where the phone's voice is still used, on purpose: the vocabulary cards
  (`lib/widgets/topics/word_cards.dart`), "Say again"
  (`lib/screens/say_again_screen.dart`), the appointments
  (`lib/appointments/appointments_page.dart`).
