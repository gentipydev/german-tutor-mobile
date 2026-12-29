# Grammar exercises: the report

Branch `feature/grammar-exercise-polish`, from `bf59261`, 45 commits. Nothing is pushed or
merged, no package is new, the backend and the content are as they were. Every finding, state,
movement and time is in `plan.md`, every choice with what was rejected in `DECISIONS.md`.

![Before and after](report/before_after.png)

## What changed

| | Before | Now |
|---|---|---|
| **F0** voice | the phone's voice read answers and rules | gone, with its speaker, switch, mark, room and saved setting; a test holds that no exercise can reach it |
| **F1** a miss | green, like a right answer | an amber word with a broken edge on a white sheet, and an open loop; a right answer: a sage sheet, a whole edge, a check |
| **F2** the verdict | never in words | one line on every page: "Richtig", "Fast", "Noch nicht", "Noch nicht ganz"; a screen reader says the same |
| **F3** the rule, text 1.6 | cut off by the foot, on the small phone often out of sight | in sight at the end of every exercise, on both phones |
| **F4, F7** the page | a small paper between empty bands; an empty box over a choice | one sheet from the task down, the sentence its focus; over a choice the meaning asks the question |
| **F5** new gestures | no hint | each shows itself once, stops at the first touch, and the phone remembers it |
| **F6** the loose word | plain, up under the paper | a pill like every other answer, in the same place |
| **F8** times | 57 numbers outside the shared classes | the exercises' times are listed with what they mean; what means the same has one time |
| **F9** smoothness | not measured | `integration_test/exercise_frames_test.dart` measures five moments |
| **F10** turn and end | a page left in two ways, then a gap; four of six sentences in sight | one strip that folds into its dot; all six sentences, what comes back, what comes next |

Besides: after a miss the word that decides lights up before the wrong one changes; what is written
flies into its sentence; the letter keys are 48 pt wide; what is struck through is heard as that.
All kinds were gone through frame by frame: as an answer lands nothing jumps, no text is read through
another, and what is on its way keeps its speed. Each of these is held by a test.

## Tests

| | Before | Now |
|---|---|---|
| Full suite | 7,707 passed, 3 skipped, 0 failed | 8,334 passed, 3 skipped, 0 failed |
| Analyzer | nothing | nothing |
| 17 kinds, open, right, wrong and "Weiß nicht", light and dark, 390×844 and 320×568, text 1.0 and 1.6 | the rule cut or out of sight in 8 kinds | 544 pictures: nothing overflows, every rule in sight |
| From the last tap until the last word is at rest | up to 2.8 s | up to 1.67 s; it can be read after 1.53 s |
| Blind test, six fresh reviewers: right or missed? | – | 480 of 480, 384 of them without colour, 128 without the verdict's words, too |

Put together on trial with today's `main` (`306fc75`, 29 December): no conflict, nothing from the
analyzer, 8,641 passed, 3 skipped, 0 failed.

## The main decisions

- **Everything about a sentence stands on one sheet:** verdict, forms, reason, rule. Only its lower
  edge moves, so the sentence stays where it is as the answer lands.
- **A miss differs in four things, three of which need no colour:** sheet, sign, edge, word. Amber,
  not red; the accent stays for rules and for what can be touched.
- **Where sentence and rule have no room together,** the sentence is seen first, then the page goes
  on to the rule and waits. Smaller letters were rejected: large text is what the learner chose.
- **A gesture shows itself on the real thing,** which moves as if a hand had it. No drawn hand, no
  sentence about it, and never the right place.
- **Two changes touch files next to the logic, not the logic:** the reasons in `why_wrong.dart` say
  "bei dir" where "hier" was wrong by the time it is read; and a change no longer offers the word that
  its own task has already moved (15 of 76 real ones).

## Where the phone's voice is still used

On this branch in three places, unchanged as asked, each only where there is no recording: the
vocabulary cards (`lib/widgets/topics/word_cards.dart`), "Say again"
(`lib/screens/say_again_screen.dart`) and the appointments
(`lib/appointments/appointments_page.dart`). On `main` it left these three on 28 December
(`6630f10`), and only the grammar had it. **So once both are together nothing in the app calls it**:
then `UnitSound.say`, `canSay` and the package `flutter_tts` can go. That is left for after the
merge.

## Not verified

- **VoiceOver.** Labels, order and language of all 17 kinds are held by tests; nobody has heard them.
- **Smoothness on a phone.** The iPhone couldn't be reached, and the simulator, where the test runs
  through, says nothing about it. With the phone unlocked and connected
  (it puts the test app in the app's place, `--keep-app-running` keeps the saved data):
  `flutter drive --profile --keep-app-running -d <phone> --driver=test_driver/exercise_frames_test.dart --target=integration_test/exercise_frames_test.dart`
- **A real thumb, and Android.** Gestures were tried on an iOS simulator with real touches.
- Tools: the analyzer, the tests and restarts ran on the command line, not through the Dart server.
  Marionette's logs need a package, and my one attempt with sequential-thinking was stopped, so I
  went on without both. Xcode and Rive weren't needed.
- Known and left: at text 1.6 on the small phone the verdict can be scrolled away once the page has
  gone on to the rule, and a long noun is small in its narrow column.
