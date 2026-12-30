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
  mark, in `rule_scene_view_test.dart` the two of the stage's speaker. One group of
  `said_sentence_test.dart` held more than that by the way, that every word has its
  place on the paper. The code review missed it; it is back in `exercise_page_test.dart`,
  for all 14 kinds with a sentence, with English and without.
- **Held instead by `test/exercise/no_phone_voice_test.dart`:** with a voice at
  hand all 17 kinds, a round, its end and a rule's stage stay silent, they go on by
  themselves to the frame as on a phone without a voice, and the source can't
  reach `UnitSound.say`. The delivery tests also expect silence now, for every rule
  at every stage.

## Slice 1: one sheet, a verdict on it, the rule in sight (F4, F7, F1, F2, F3)

- **A miss is amber on a white sheet, with an open loop and a broken edge; a right
  answer sage on a sage sheet, with a check and a whole edge** (`verdict.dart`,
  `CardLook.reveal`). Right and missed differ in four things, three of which need no
  colour. Rejected: an amber sheet (looks like dirt on the cream page, louder than a
  success in dark mode); a grey word (the eye doesn't find what was put right).
- **One visible line says how it went:** "Richtig", "Fast", "Noch nicht", "Noch
  nicht alle" ("Noch nicht ganz" since the blind test), with its English at A0 and A1.
  A screen reader says the same words.
  "Weiß nicht" gets "Noch nicht", too: it comes back like any other miss. Never a
  count.
- **The sheet begins under the task, and the sentence has its middle there, a third
  of the way down** (`PageZones`). Rejected: only larger type (the blank bands stay),
  a paper as tall as the page (the sentence floats), a paper that grows as the answer
  lands (the sentence would move, R5).
- **What the learner touches on the paper itself (Warum?) stands at 40 %, not at a
  third:** nearer to the thumb, and the middle of its sheet, which ends at 80 %. The
  loose word's sentence stood there, too; its pill is at the foot now, so it has a
  third like every other.
- **What is said under the sentence has its room measured beforehand.** If it needs
  the task's room, the task leaves as a whole: it is there or it isn't, never cut in
  half. On 390×844 at normal text nothing moves at all; on 320×568 the sentence goes
  up by the task's height (26 to 73 pt), smoothly and only there.
- **Where sentence and rule don't both fit** (large text), the finished sentence is
  seen with its sign for 1.1 s, then the page goes on to the rule, and from then on it
  waits for the learner instead of turning by itself. Rejected: smaller letters for
  the reason (large text is what the learner asked for).
- **Choice has no empty box.** The meaning is the question, 20 pt, in the middle of
  the sheet; without English there is no sheet, and the picked card opens into it.
  Its sentences keep to one line each at large text as long as their letters are still
  a fifth larger than at normal text.
- **What was said aloud is neutral until the learner has judged it** (it used to turn
  sage before that).

**Tests that held the old design, and what they hold now:**

- `exercise_page_test`: a sentence's room is 186, not 202 (the sheet has its room on
  both sides of the reason); Warum?'s sentence is held to the middle of its sheet
  instead of "at most 40 pt over the middle of the page"; the edges count the loose
  word's as well.
- `fingers_test`: shadows are read from both kinds of decoration; a choice is touched
  at 700 ms, as its card is the paper by then; labels begin with the verdict.
- `repair_test`: the row of forms stands inside the sheet.
- `deck_view_test`: missed rows are found by their broken edge, not by a missing
  fill; the card is larger (36 pt on 264×168, on a small phone 30 pt on 212×112).
- `word_parts_view_test`: the letters may move 20 pt in a frame, not 16, as they are
  larger; a jump would be 75 at least.
- `card_exercises_test`, `answered_sentence_test`, `deciding_word_view_test`,
  `course_harness.sortedNow`: labels and lines with the verdict in front.
- `loose_word_fits`, `word_parts_fits`, `deciding_word_fits`, `deck_fits`,
  `delivery`: ask for every real sentence whether its rule is in sight, too.
- New: `verdict_test` (words, signs, contrast, labels of all kinds) and
  `rule_in_sight_test` (17 kinds, four phones and sizes, right, wrong, "Weiß nicht").

## Slice 2: the loose word is a pill like any other (F6)

- **It is an `AnswerPill` in the answers' zone, 52 pt tall, bold, until it is a word
  of the sentence.** The code has a rule for that ("What the learner puts in stands
  in bold"), and the loose word was the one exception. The only reason found for its
  old place was a shorter way for the finger; but there it lay half on the sheet's
  edge now.
- **It dissolves into the sentence only after its verdict was seen on it:** a right
  one is sage for 120 ms first. Rejected: handing the tile over to the paper's painter
  as before (two drawings of one thing, which must match to the pixel).
- **Its docks are 48 pt apart, not 44** (R6), and may lie 8 pt over the line's end for
  that.
- Tests: `word_rail_test` and `loose_word_view_test` hold the pill instead of the
  painted tile: its size, that it is clear of the sheet, grows and becomes a word
  without a jump, and its looks. In `exercise_page_test` its page is held to what holds
  for every page with its answers at the foot, not to Warum?'s any more.

## 1.6 s, whatever the answer (R3)

- **A wrong answer took up to 2.8 s, also before this branch** (until the last word is at
  rest; by that measure 1.67 s at most now). It stood 900 ms with
  its reason under it, then changed over 1,300 ms. Now it is seen to be wrong for 260
  ms, or 520 where its forms show which one it was, and changes in 1,000 ms
  (`ExerciseTiming.seesWrong`, `seesWhy`, `mends`). The reason isn't lost: it stays
  under the finished sentence, and the page waits. Rejected: letting everything move at
  once (nobody sees what moved), and a shorter way (the letters would flash).
- **A rule's stage keeps its 1,300 ms** (`StageChange.pace`): there the change is what
  the learner came to look at.
- **Answers that weren't picked are gone in 150 ms, from the tap on**, so that the sheet
  never goes down over what is still there. What is said shows only as far as the sheet
  is there (`_RenderSaid`).
- Tests: new `time_to_sentence_test`; `repair_test` and `loose_word_view_test` look at
  the same things at earlier moments, and `topic_harness` waits as long as it takes now.

## What is written goes into the sentence

- **The word or the sentence goes from the line it was typed on to its place**
  (`TaskSheet.asked`, `wrote`, `FlowSentence.from`). Before, the asked and the finished
  sentence lay over each other for a quarter of a second, and the paper sank 30 pt and
  came back while the keyboard left. Rejected: a cross-fade with better timing (two
  sentences in one place are never readable).
- **The paper goes straight to where it will stand** (`PageZones.comingFrom`): the page
  is laid out for the room it has without the keyboard, from the first frame on.
- **Once it is answered, the task stays as large as it was** (`_Way.follows`). At text
  size 1.6 it grew back as soon as the keyboard gave room, in one frame, and pushed the
  sentence down by 14 to 85 pt just as the answer landed (R5).
- **The hint for a second try has its room before the sentence's size is chosen**, so
  the sentence stays in sight above it; the page scrolls to the hint only where there is
  no room for both. `RuleTask.looks` only measures; judging isn't touched (R9).
- **"Zeigen" shows the sentence first, then its rule.** Both used to come at once, the
  rule for a moment without its sentence.
- Tests: new `written_lands_test` (where it starts, that nothing is there twice, that the
  paper never leaps on four phones and sizes, less motion).

## Slice 3: a gesture shows itself once (F5)

- **What can be taken moves as if a hand had it, and everywhere it could go shows, all
  of it at once.** The thread of Warum? swings under its sentence and every word it could
  be drawn to is softly marked; the loose word rises and all its docks show; the parts of
  Wortbau and the endings rise one after the other and the open places expect them; the
  deck's first card leans to one side and then to the other, each time with its column.
  None of it says which is right. Rejected: one tile that goes to one place (gives the
  answer away, or points at a wrong one); words ("Zieh die Karte …": one more line to
  read, in German for A0); a drawn hand (it isn't part of the sentence).
- **It begins 1.2 s after the page came, 0.7 s a step** (thread and card take two), on
  the one spring, without a haptic. The first touch ends it, wherever it is, also on the
  round's head (a global route: a `Listener` on the page missed that), and still counts:
  a tile in the air can be taken, a dock that shows can be tapped.
- **The phone remembers it, each gesture by itself** (`KnownGestures`, one line beside
  who teaches). Whoever drags has found it; whoever answers sooner sees it on the next
  such page. Rejected: the learner's document (`LocalMarks`): it goes when they sign out,
  and what a hand knows doesn't belong to an account.
- **Not for a screen reader or a switch:** there everything is a button. With less motion
  it is the same, at once.
- **The ring to pull is 12 pt wide instead of 9** and hangs 2 pt lower. What finds the
  finger is the whole lit word, as before.
- **An ending's pill is only lit as long as its tile is away.** It still was as the tile
  came back, so it flashed blue under it; before this branch, too.
- Tests: new `shows_once_test` (five gestures: shows once, goes back, nothing answered or
  felt, any touch ends it, an answer or a finger in the middle of it counts, less motion,
  a screen reader, a phone that can't remember). In all other tests every gesture is
  known, so nothing moves by itself there.

## Slice 4: the page turn is one movement (F10)

- **What goes and what comes are one strip.** Both set off together and come to rest
  together, on the one spring, in the 600 ms it always took; the next page begins where
  the one before it ends, measured (`PageTurn.behind`), so they never lie on each other
  and there is always a page to look at. Before, the paper folded in 460 ms and the next
  page began 140 ms later and at most 260 pt below its place: for some 100 ms there was
  next to nothing on the screen. Rejected: pages side by side (that is how the topic's
  steps move; here a finished sentence goes into its dot).
- **All that is finished goes into the dot as one:** the sheet with its verdict and its
  rule, and the table that was sorted under it. Before, only the table folded there, while
  the sheet above it faded where it stood.
- **A task that is asked again stays as it is,** to the pixel. It used to go out and come
  in again with the same words.
- **Both set off once the next page is built.** That takes longer than a frame, and the
  way began with a leap; on the simulator the paper was a third smaller in its first
  frame.
- **The paper keeps its look until it is hardly larger than a word,** then takes the dot's
  colour. Before, it flew as a blue block of some 90 pt.
- `ExerciseTiming.fold` and `comesAfter` are gone: there is one time for the turn.
- Tests: `round_test` holds that the next page only goes up and is never on the one that
  goes (sentence and table, 390×844, and 320×568 at 1.6, where the task moves, too), that a
  long first frame takes nothing from the way, and that a task that stays is the same
  picture all the time. Its helper `next` pumps the frame in which the page is built; the
  dots of the end open 30 ms later than they did, as the last paper takes that much longer.

## Slice 5: the round's end, and the way in (F10)

- **The end says three things, each once and in its place:** the sentences (what was
  practised), "Kommt bald wieder." on the missed ones (what comes back), and over the way on
  how the rule is asked next time (what comes next). Rejected: that line under "Geübt" (a
  dense head, an empty band over the button); a broken amber edge round a missed card (the
  loudest thing on the page).
- **What comes back has the sign it had on its page,** the amber loop, instead of the accent,
  which marks rules. At the foot it isn't said again.
- **What comes next is said after every round, from the second stage on.** It used to be
  there only when the rule had just moved on, and one miss hid it even then. At the first
  stage nothing is new; there the missed sentences say that they come back.
- **All six sentences are in sight at 390×844,** also with two misses; before, four were.
  "Deine Sätze" is gone (it said nothing new), the ring stands where the dots were, and "Noch
  eine Runde" is a quiet link beside the button, like "Regel lesen" on the rule's page. So
  "Weiter" stays where every page of the round had it.
- **The dots begin to open 100 ms after the last page begins to go,** not after it is gone:
  the page was empty for some 240 ms. A sentence on its way passes behind those that are
  there, and its words come once its paper is as good as in its place.
- **From the rule to its exercises, and back, the paper stays** (`SamePaper`), and so does the
  title, one word that travels and never two that fade: only the words on the paper change.
  Before, the page was nearly blank for a moment, though both have the same sheet in nearly the
  same place. Rejected: the rule folding into a dot (it isn't an exercise that is done).
- **"Üben" tapped twice is no answer:** "Weiß nicht" stands where "Üben" was, and from 300 ms
  on a second tap counted as a miss. Now the page waits `ExerciseTiming.touch`, as at a turn.
- Tests: `round_test` and `grammar_card_test` held "Deine Sätze", the line at the foot and the
  accent's edge; they hold the new end now (signs, what is said at each stage, all six in
  sight, "Weiter" in its place, 48 pt, when the dots open, who passes behind whom), and the
  way in (paper and title in every frame, the double tap, back halfway, less motion).
  `task_views_test` held that nothing is said at the last stage; it says how it is asked
  again.

## Slice 6: finger-wide (G1)

- **ä ö ü ß take 48 × 48 pt each, also at 320 pt with large text**, and stay in one row
  with the button, on the paper's left edge where there is room for that. They were 40 wide.
  Rejected: a second row for them (over a keyboard there is no room for two), and a narrower
  gap between the visible keys (then they read as one bar).
- **No answer is narrower than 48 pt** (`PillRows`): with large text on a small phone the
  endings "e" and "t" were 45 and 39 wide.
- **In Wortbau a part can be taken, or tapped, right where it is wrong.** It sits there for
  0.42 s and then goes home; until now a finger had to wait for that (R5: no tap is lost).
- Tests: `exercise_page_test` asks for 48 pt in both directions for every answer of the 17
  kinds, on both phones and at both sizes; it used to ask for 43 in height.
  `word_parts_view_test` has a new one for the part that is wrong.
- **At the writing page's foot the one button is gone before the other can be read**, as at
  every other page's foot. Both faded at the same time, one over the other.

## Slice 7: one time for one thing (F8)

- **Merged only what means the same; the list is in `plan.md`.** Seven meanings had more than
  one time or name; they have one now. 32 other times in the exercises keep theirs, with a
  name where they stand. Rejected: a class with all of them (most are used once, and are
  understood only beside the animation they belong to), and fewer, rounder numbers.
- **An eighth came out of the code review: a sorted word turned for 900 ms in the table, for
  520 on the deck.** They were kept apart at first, as one of them flies meanwhile. But the
  last word of a table, picked wrongly, could be read only after 1.9 s; it is 520 for both
  now (`ExerciseTiming.turns`).
- **A wrong word stops at the deck's door for 260 ms, not 300,** as it does everywhere else.
- **Answers go in 150 ms where there is nothing left to pick, not 300.** They were still
  there, half pale, while the sentence already moved, and drew the eye away from it.
- **A wrong part in Wortbau keeps its 420 ms.** It looks like the same thing and isn't: there
  the learner reads the word it makes and tries again, and doesn't wait for it (it can be
  taken at once).
- **`SaidWords`** is how something is said on the sheet, for the rule under a sentence and for
  the table's and the deck's. The latter came in after a wait of their own, as if they were
  something else, and only they took no touches, which nothing needed.
- No picture changed. `deck_view_test` held the 0.3 s at the wrong column's door; it holds
  0.26 s now, as narrowly as before. `time_to_sentence_test` keeps its own 1600: it holds the
  brief's number, not the code's.

## Slice 8: how smooth it is (F9)

- **`integration_test/exercise_frames_test.dart` measures five moments** (the deck, a sentence
  that changes, one that is put right, five page turns, the round's end) with the lab's
  exercises and the lab's hand, so every run does the same. Two runs on a simulator counted
  the same frames, give or take five in a hundred.
- **It listens to the engine's own frame times** (`addTimingsCallback`) and keeps only the
  frames of the moment it watches. Rejected: `traceAction` and `watchPerformance`, which need a
  way to the VM service from the phone and count garbage collection as well.
- **It judges nothing.** It asserts that each exercise was really answered and had frames; the
  driver prints a table with the late ones. A limit in the test would fail on a simulator,
  whose numbers mean nothing.
- **`--keep-app-running` is part of the command.** Without it `flutter drive` takes the app off
  the phone in the end, with all that is saved in it (`drive_service.dart`, `stop`).
- **Found by it: the lab's hand never threw a card.** It moved at 380 pt/s, and a throw counts
  from 500. It is as fast as a thumb now, and `exercise_lab_test` lets it answer every kind by
  carrying, too.

## Phase 4: what a screen reader meets

- **All 17 kinds were read as a screen reader meets them,** open and after a wrong answer;
  `test/exercise/spoken_test.dart` holds every line of it, its order, and that every word is
  marked as German or English. How it sounds only an ear can say: a pass with VoiceOver on a
  phone is open.
- **What is struck through says so: "Durchgestrichen: Ich heute gehe ins Kino."** A line can't
  be heard, and the wrong sentence was read as if it stood there (`StruckWords`, one widget
  for the choice, the writing page and the pills). Rejected: leaving it out (then nobody hears
  what became of the answer).
- **In "Warum?" the sentence is read first, then its words.** They stand in front of the
  sentence for a finger, and it was read in the middle of them: "Ich, helfe, meinem, Ich helfe
  meinem Bruder, Bruder".
- **A built sentence is heard as a whole once it is answered,** not its tiles one by one as well.
  The word in a gap stays a button that is dimmed: that is where a screen reader is by then,
  and what it stands on must not go away under it.
- **"Laut sagen" is held to the rule in sight, too** (`delivery.dart`): every real sentence at
  1.6 on the small phone. It was in sight, and yet not right: see the end of this file.

## Phase 4: the blind test

Four fresh reviewers, none of whom knew the design, were shown shuffled, numbered pictures of
answered exercises and asked for each one: right or missed? They got **320 of 320**: 96 in
colour, 96 in greyscale, 64 in greyscale with the verdict's words covered, 64 in greyscale with
large text on both phones (one of these called a guess). "Laut sagen" isn't in it: there the
learner says how it went. What they said besides:

- **"Noch nicht alle" over a table that is full can be read as "there is more to do".** It is
  "Noch nicht ganz" ("Not quite") now, what a quiz says there, and a plain "Noch nicht" if
  nothing was right (`Verdict.ofAll`). Rejected: "Noch nicht alle richtig" (at a glance the eye
  finds "richtig", and with large text the small phone has no room for it).
- **The loop alone could pass for a button that repeats.** Kept: it never stands without its
  word, and it means what it looks like, that this one comes back.
- **On a dark right answer the marks behind the words nearly vanish in greyscale.** Kept: they
  differ in colour, not in lightness, and beside each of them stands something that needs none:
  the line with its dot, the underlined ending, the number.
- **With the largest text on the smallest phone the verdict can be scrolled away** once the page
  has gone on to the rule (`choice`), or stand half in the fade. Kept: it was seen with the
  sentence for 1.1 s, the fade says that there is more, and reason and rule take all the room.

**Once more at the end,** as a missed noun had got its article's colour since: two other fresh
reviewers, 96 pictures in greyscale and 64 in greyscale with large text and the words covered.
**160 of 160,** none of them a guess. The hardest were three where the page had gone on to the rule
and only the sentence about the mistake was left to tell.

## Phase 4: the design critique

A fresh reviewer who saw only pictures and films named the ten weakest points. Each was
checked in the code, in films or over the real content first.

**Put right:**

- **The reason says "bei dir", not "hier".** It is read once the sentence has become right, and
  there "„schwimmen“ steht hier vor „kann“" was wrong. Only its words change, in `why_wrong.dart`
  and `loose_word.dart`, not what is judged (R9). "Hier" stays where it speaks of the right
  sentence ("ist hier zu viel").
- **A noun that was missed keeps the colour of its article,** paler, with the broken edge. In the
  table of der, die and das it had lost the very thing that was missed.
- **A change only offers words that can still be the answer** (`ChangeStep.offered`). "Beginne mit
  „Heute“. Welches Wort wechselt?" offered "heute", too, and picking it was "Noch nicht" for
  something true. 15 of the 76 real ones are concerned; the right word is always among those that
  are left. Neither the format nor the judging changes.
- **A word in the air passes clear of those that stay.** It is lifted by the size of its letters
  and hides 3 to 4 % of the verb, not up to 30.
- **What decides shows itself before the word changes** (`AnsweredSentence.leads`). What belongs
  into a gap can only be told from what stands around it: "am" from "Montag", "habe" from
  "gesagt". So after a miss and after "Weiß nicht" that lights up first and its line runs to the
  gap, also where the rule's sign begins in the gap (103 of 693 real ones); then the word gives
  way, and its ending is marked last. It is 0.45 s faster than before, when the sign waited for
  the word. Rejected: the same after a right answer (the learner has found it, and the sign keeps
  the rule's own order), for sentences to build (there the way of the word shows it), and in a
  choice (of 200 real wrong options 25 have a deciding word beside what changes).
- **At the second try in writing nothing leaps any more.** The hint and the answer were one thing
  to the page, so the sentence fell by up to 181 pt in a single frame; now it glides to its place
  as after the first try. The hint pushed the line to write on out of sight on a small phone; it is
  shorter now, and shows one letter more than is right.
- **What waits its turn can be read:** the rows of a table of endings at 4.9:1, not 2:1, the lines
  something goes to at more than 3:1.
- **A closed row at the round's end says which words were sorted,** not only "der die das".
  Rejected: the practised word in bold in every closed row (that list is calm on purpose, and the
  open row shows the word with its sign).

**Looked at, and kept:**

- *What was put right in the accent, and amber only for what the learner wrote.* The accent marks
  rules and what can be touched, never a verdict.
- *The pictures for Wohin? and Wo? don't show movement.* On a still they don't. They play in a
  loop, and with less motion the arrow or the point stands from the start.
- *The picked word should fly to its place in a changed sentence.* The verb stays there and the
  others move around it: that is the rule.
- *A larger sentence at 1.6, and the × in the task's row.* A larger one leaves no room for verdict,
  reason and rule beside it; the row belongs to the frame of all courses (`CoursePageFrame`).
- *A card that turns while it flies; "Weiter" there from the verdict on.* The turn takes no time of
  its own that way, and nobody has to wait for a button.
- *EN on the rule's page.* The brief keeps it.
- *The ring of "Warum?" swings near the English line.* It stays 2 pt clear of it.
- *Uneven gaps under the sentence.* The first of them is where tags and brackets hang.
- *Three lines where two would do.* A line is broken once, for any order of the tiles, so that
  nothing jumps. Narrower pills would save a line in 16 of 581 real sentences, and would then look
  different from page to page.
- *The ring at the round's end.* It is the rule's own (`PracticeRing`), older than this branch.

## Phase 4: the code review

Three reviewers (views, shared layer, tests and lab) found 32 things. All were true and are put
right. What a learner notices of it:

- **With less motion a wrong answer stands 0.7 s with its verdict,** then what is right is there
  at once (`ExerciseTiming.standsWrong`). In a choice it was gone after 156 ms, in a change nobody
  saw it. `repair_test`, `deciding_word_view_test` and `loose_word_view_test` held "at once".
- **A second tap on "Weiß nicht" doesn't leave the answer out** (older than this branch): "Weiter"
  comes in its place, so the foot waits 0.25 s after a tap on a button of its own.
- **Where a card goes by itself, to show what can be done, isn't the learner's way.** A finger that
  took it there had already chosen a column.
- **Wortbau: "Weiß nicht" takes back every wrong part,** also one that is still flying.
- **In a topic the round's end has room for its link** beside the sign to swipe, which is wider than
  a button.
- **The sheet under a sentence only goes down,** what comes back from where it was scrolled to stays
  in its window, and nothing is measured or painted twice while an answer lands.

The rest were tests that let too much pass: which words stand on the paper, whether they are at
rest, whether a page waits at its rule, how long a reason stays, which voice reads a line. Each new
check was seen to fail with the old code, or with broken code. Done differently from what was asked:
on the lab's small phone the writing page still reads the real window, as it does on purpose; the
lab says so, and the widget tests hold the real sizes.

## Phase 4: found on the way

- **How large a sentence to write is** (`TaskSheet.of`): it has room for its hint if that costs one
  size at the most; else it is as large as anywhere, and the task leaves for the hint. So it doesn't
  change its size while the keyboard rises, or as the hint comes. Rejected: always the room (every
  sentence would be smaller for something few see), and never (that was the leap).
- **Said aloud, the finished sentence stays until it is judged** (`ExercisePage.compares`). On the
  small phone the page went on to the rule and took away what the learner has to compare with. Now
  it goes on once they have said how it went, and waits there with "Weiter"; where there is room for
  both, nothing changes. Rejected: the rule in the foot's empty place (a layout for one case).
- **A sentence to say that is too long even at the least size is set a little smaller,** as in a
  gap. It had the largest letters and the room of its question, and the rule stood on the words of
  its answer: 49 of 923 real ones, at 1.6 on the small phone, also before this branch. No test had
  seen it, as nothing overflowed; `expectRuleInSight` looks for it now, on all pages.
- **As the deck comes in, no word shines through the card over it.** A deck is dealt from below,
  and for 0.2 s two or three words were read through each other, also before this branch. Each
  card shows its word now as soon as the one over it is all there. Rejected: the first card first
  (then it isn't a deck).
- **In Wortbau the sheet ends over the word that is being built.** The rule had its room under the
  reason from the start, as on every page; but here the learner goes on building after a miss, and
  the sheet ran behind the word for as long as that took. That came with this branch's one sheet,
  and no picture showed it: they are of open and finished pages. The rule gets its room as the word
  leaves (`PageReason.alone`). Rejected: a smaller word, or the reason beside it.
- **In a changed sentence the word that was tapped goes with the others where the sheet needs its
  place,** on the small phone. It lay on the verdict there, and was read through the rule as it
  left. Then every kind was gone through frame by frame, right, wrong and "Weiß nicht", on both
  phones at 1.0 and 1.6: what still lies on something said is a word on its way, or one that is
  about to fly.
- **One text has left before the next can be read.** The reason in Wortbau, after a second wrong
  part, and a wrong sentence that steps down for the right one were read through each other for a
  tenth of a second. Now the one goes in 150 ms and the other comes after it, in the same time as
  before. Rejected: a cross-fade that is only shorter (it blurs just as much). `reads_clear_test.dart`
  looks for text read through text in all kinds.
- **Nothing leaps.** Three things went from standing still to somewhere else within one frame. When
  a built sentence is put right, its words that have no free way fell by as much as the page had
  been scrolled (161 pt on the small phone at 1.6), and the one tapped last slid over the English
  line as it faded. And what a written sentence means was up to 89 pt further down. The code of the
  first two is older than this branch, but they show only on a scrolled page, which is more frequent
  since the task leaves as an answer lands. Now a tile and its place are shifted together
  (`TileBody.shift`), and the meaning goes along with its words. `no_leap_test.dart` looks at every
  word of every kind in every frame, for all three answers.
- **In the frame an answer lands, nothing looks different yet.** Compared picture by picture, a
  millisecond before and at that moment, 12 of the 17 kinds had 17 to 244 patches of 12 pt that
  changed at once: the paper was there where the answers had stood, the pressed button was gone,
  the places for a loose word vanished, a picked card jumped to its full size. Now it is two at the
  most (a tile's shadow). Where the page is longer than its window, that opens (`EdgeFade.opens`):
  the edge where it was fades in 150 ms, what is behind it comes in within 300. Where new answers
  come ("Laut sagen"), it closes, and they come once it has. `same_frame_test.dart` holds it.
- **What is on its way keeps its speed.** First the verdict, then the rule send the sheet's edge
  and the paper further while they are still going, and each time both nearly stood still and set
  off again. The app's one curve can begin as fast as a thing goes (`SettleCurve.going`); from rest
  it is what it was. Rejected: to wait for the first way to end (the rule comes later), and a
  spring simulation beside the curve (a second kind of motion).
- **A word on its way to the paper is whole until it is there.** On a small phone its place can be
  out of sight, and it was cut like its place from the start: gone in one frame. A word struck
  through there was never seen to step down (`onto_paper_test.dart`).
- **A word that is carried keeps to the room between the task and its sentence.** With large text
  on the small phone it was cut to a third of itself by the window's edge while it passed over the
  first line, and it is the word the rule is about. It is lifted less there (`FlightPlan.of`,
  `room`), and covers a little more of the word it passes (`stays_in_window_test.dart`). Rejected:
  the paper standing lower (it pushes the reason out of sight), and the word over the round's dots.
- **In a table of endings each row has its own light.** One animation lit them all, so the row just
  answered lost its fill in one frame.
- **Tests that looked at something that is elsewhere now, and hold the same:**
  `sheet_goes_down_test` measures the sheet's real lower edge, `no_leap_test` counts the letter keys
  as part of the keyboard they leave with, `shows_once_test` asks the rows of a table whose turn it
  is, not their painter.
- **Tests that held the old order:** `answered_sentence_test` (the sign waited for the right word)
  and `repair_test` (from B1 on, without a reason to read, the letters turned sooner; now what
  decides is seen first there, too). `spoken_test` has the rule of the lab's written sentence,
  which has a sign now like all real ones.
