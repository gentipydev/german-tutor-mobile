# Grammar exercises: the plan

What is wrong, what it becomes, and in which order. The rules (section 3 of the
brief) are quoted as R1 to R12. Reasons and rejected ways are in `DECISIONS.md`.

## 1. The findings, checked at `bf59261`

| | Finding | Checked | Evidence |
|---|---|---|---|
| F0 | The phone's voice reads in grammar | **yes**, fixed | `97635ef`; `test/exercise/no_phone_voice_test.dart` |
| F1 | A miss ends up looking like a right answer | **yes** | `exerciseLook`: `right` and `reveal` were one colour. In the "before" pictures `hear_build`, `parts`, `place`, `change` and `say` are the same to the pixel but for the answer; `gap`, `article`, `build`, `choice`, `parts_two`, `place_word` differ only by a reason. A sort with misses ended with a green check, endings marked a miss in the accent, the round's end with the accent's edge |
| F2 | The verdict is never put into words | **yes** | No view had a label or a live region that says right or wrong; only the finished sentence and the reason |
| F3 | The rule is cut off at large text | **yes, and wider than said** | At 1.6 on 390×844 the foot cut `build`, `choice`, `place_word`. On 320×568 no rule at all was in sight in `gap`, `build`, `choice`, `change`, `place`, `place_word`, `rail`, `parts_two`; `write` and `article` cut the row of forms |
| F4 | The page feels empty | **yes** | Measured at 390×844: the paper took 11 to 24 % of the page (now 40 to 49 %). In `gap` a bare band of 109 pt stood over it and one of 232 pt under it; the sentence was 26 pt at most |
| F5 | New gestures aren't discoverable | **yes** | Only `CaseBoard` shows itself. Warum?, Satzbahn, Wortbau, the deck and endings have no hint; the deck's only sign is the edge of the next card |
| F6 | The same control looks different | **yes** | `RailInk` draws the loose word in the sentence's regular weight, `LooseWordView.home` puts it 76 pt under the paper; `AnswerPill` is bold and stands over the foot |
| F7 | Choice shows an empty box | **yes, worst at A2** | No choice in the 42 cards has a `sentence` (A0 8, A1 44, A2 30 exercises). With English the box held one small line; at A2 it was only empty |
| F8 | Timing is scattered | **yes** | 83 literal durations in the exercise views and their parts, 26 of them in the shared timing classes (`ExerciseTiming`, `StageTiming`, `PressTiming`): 57 outside. Audit table: slice 7 |
| F9 | Smoothness isn't measured | **yes** | `integration_test/` has one file, the data layer |
| F10 | Page turn and round's end | **yes** | The turn: the paper folds, but the reason under it fades by itself, so one page leaves in two ways. The end: "Kommt bald wieder" on each missed card, and once more at the foot, in the accent that marks rules |

**Found on the way, in scope:**

- *G1.* The letter keys ä ö ü ß are 40 pt wide (R6: 48).
- *G2.* What the learner says aloud was shown in sage before anyone had judged it.
- *G3.* A picked choice became the paper with a jump in its English line.

## 2. F1 with F2, and F4: two and more versions, one choice

**F1, how a miss looks.** Built and compared on `gap`, `build`, `change`, `sort`,
`endings` and `place_word`, right and wrong, in light, dark and greyscale:

| | Version | Judged |
|---|---|---|
| A | Amber word on an amber sheet | Looks like dirt on the cream page; in dark mode it is louder than a success |
| B | Neutral grey word, white sheet | Calm, but in colour the eye doesn't find what was put right |
| **C** | **Amber word on the white sheet; right: sage word on a sage sheet** | **Chosen.** Right and missed differ four times: sheet, sign, edge, word. Three of them need no colour |

The greyscale test rests on shape: a check on a full round against an open loop
with an arrow ("it comes back"), and a whole edge against a broken one.

**F2, a visible verdict?** Yes: one line under the sentence, "Richtig" or "Noch
nicht", with its sign. It costs one line, it is the same on every page, and it is
what a screen reader says as well. No count, no praise, no reproach (R1).

**F4, the composition.** Built and compared on all 17 kinds:

| | Version | Judged |
|---|---|---|
| V1 | Same zones, larger type | The bands stay |
| V2 | The paper fills the page | The sentence floats; answers and paper become one block |
| V3 | The paper grows when it is answered | The sentence moves as the answer lands (R5) |
| **V4** | **A sheet from the task down, the sentence in its middle** | **Chosen**, with the sentence a third of the way down. At 29 % it stood too near the task |

The sheet begins 16 pt under the task and ends as far under the sentence as over
it. What is said later (verdict, forms, reason, rule) comes onto the same sheet,
whose lower edge goes down for it, so the sentence never moves. On a tall phone
the sentence is up to 32 pt where it needs no more lines for that. Answers keep
their place over the foot.

**F7** follows from it: with English the meaning is the question, 20 pt, in the
middle of the sheet. Without it there is no sheet; the three sentences are the
page, and the picked one opens into the sheet.

**F3** follows, too: what is said has its room measured beforehand. If it needs
the task's room the task leaves as a whole; if that isn't enough the finished
sentence is seen with its sign for 1.1 s, then the window goes on to the rule and
the page no longer turns by itself. What is hidden fades at the edge (`EdgeFade`).

**F6** is one control for one thing: the loose word is an `AnswerPill` from the
tray until it is a word of the sentence. It is bold (the code's rule for what the
learner puts in), stands where all answers stand, and takes the same looks:
offered, chosen as it docks, neutral at a wrong place, amber with a broken edge
while the page carries it to its own, sage where it was right. Then it dissolves
into the sentence, where it stays bold.

## 3. What each state looks like

| State | Fill | Edge | Shape or sign | Words | Haptic | Screen reader |
|---|---|---|---|---|---|---|
| **Open** | paper | accent .8, .75 pt, whole | a bold pill or card; an empty place is a pale round slot | the task | – | button, "dem" |
| **Picked up** | paper, 4 % larger, shadow | accent | it follows the finger, the place it would go to opens | – | selection click, at each new place again | not needed: a double tap does the same |
| **Chosen** | accent 12 % (dark 18 %) | accent | it stands in its place | "Prüfen" at the foot, where there is something to check | light impact as it docks | "dem", selected |
| **Checking** | as chosen | as chosen | nothing else moves, 360 ms | – | – | – |
| **Right** | word sage 16 %, sheet sage 10 % | sage, whole, on both | check on a full round, drawn once; one ring of light | "Richtig" | success | "Richtig, Right" |
| **Nearly** (typed, or a place people use, too) | sheet white | – | open loop | "Fast" | – | "Fast, Nearly" |
| **Missed** | sheet white; the wrong word as it was chosen | – | open loop with an arrow | "Noch nicht", some of several: "Noch nicht ganz" | – | "Noch nicht, Not yet" |
| **Corrected** | word amber 10 % (dark 18 %); a noun in its table the colour of its article, paler | amber, 1.25 pt, **broken**; of a noun its article's, broken | what was wrong turns into it, or stands under it, struck through | why, then the rule | – | the finished sentence, why, the rule |
| **"Weiß nicht"** | as corrected | as corrected | open loop with an arrow | "Noch nicht", the rule | – | "Noch nicht, Not yet", the sentence, the rule |
| **Not its turn yet** (a table's later rows, where a loose word could go) | none | accent, at least 3:1 | paler than what is asked now, words at least 4.5:1 | – | – | its row, when its turn comes |

- The accent marks rules and what can be touched, never a verdict.
- der, die and das keep their own colours in every state (R7). There the sheet,
  the sign and the broken edge say how it went.
- "Laut sagen" is judged by the learner: what is shown is neutral until then, and stays in
  sight to compare with.

## 4. What moves

One curve, `AppMotion.settle`, unless it says otherwise. *Less motion* is what
happens with the phone's setting on.

| Moment | What moves | From → to | Takes | Haptic | Less motion | It teaches |
|---|---|---|---|---|---|---|
| An answer lands | the word | the foot → its gap | 610 ms | dock | at once | which gap it fills |
| What landed becomes a part (F8) | a sorted word, a picked ending: the tile goes, the word stays | tile → a row of its column, the ending of its word | 240 ms | – | at once | it belongs there now |
| The last answer is given (F8) | what is left to pick from; the word that changes a sentence stays until that stands, where the sheet leaves it its place | there → gone | 150 ms | – | at once | that was all of it |
| It is judged | sheet and word take their look | paper → sage or amber, edge whole or broken | 300 ms | success, if right | at once | right, or not yet |
| The verdict comes | its sign draws itself, the word is there first | nothing → check or loop | 420 ms | – | at once | how it went |
| Something is said under the sentence | the sheet's lower edge | where it was → under the last line; in Wortbau after a wrong part under its reason, and under the rule as the word leaves | 610 ms | – | at once | that this belongs to the sentence |
| The answers have gone, and the page is longer than its window | the window opens to where they stood; where new answers come it closes, and they come after that | its edge fades where it was → what was behind it comes in | 150, then 300 ms; closing 150 | – | at once | there is more of the paper |
| The rule doesn't fit | the window; the task leaves as a whole | where it was → the rule's last line | 610 ms, once the sign was seen for 1.1 s; said aloud: once it is judged | – | at once | there is more above |
| The hint for a second try | the hint, under the line to write on; where there is no room for both the task leaves | – | 420 ms, the window 610 | – | at once | what the word looks like, not which it is |
| What was written lands | the word or the sentence, from its line; the words around it make room, the English goes down with them, or steps aside for a whole sentence; the place to write in is gone after 150 ms; the paper goes straight to its place while the keyboard leaves | the line it was typed on → its gap, or where the asked sentence stood | 610 ms | success, if right | at once | which gap it fills |
| What decides shows itself first, after a miss and after "Weiß nicht" (gaps, picked or written) | the word outside the gap lights up, its line runs to the gap; only then the word there changes, or comes; the mark on its ending is last | the word that decides → the gap | from 120 ms after the verdict; the line arrives after 450, the word changes from 400 on | – | all at once | why it has to be this word |
| Something wrong becomes right | what stands wrong is lifted, carried, set down, clear of the words that stay and never over the task or out of sight; or its letters turn; or it steps down, struck through. A word that has no free way fades where it stands, and comes in at its place | where it stood → where it belongs | seen for 260 to 520 ms, then 720 to 1,000 | – | it stands for 0.7 s with its verdict, then what is right is there | which word, which letters |
| One text takes another's place (the reason for another wrong part; a wrong sentence and the right one) | the one goes, then the other comes | – | 150 ms, the other within 420 | – | at once | that this holds now, not the one before |
| A choice is picked | its card opens into the sheet, from the size it was pressed to; the others leave | its place → the sheet | 610 ms, others 150 | success, if right | at once | this sentence is what it is about |
| A gesture shows itself once (F5) | the ring, the loose word, the parts, the card or the endings, as if a hand had them; and everywhere they could go shows | its place → towards where it could go → back | 1.2 s after the page came, 0.7 s a step (one or two); the spring | – | the same places, at once | what can be done here, never what is right |
| The loose word docks (F6) | the pill, its letters growing to the sentence's size; the other places leave | the foot → its place on the line | 360 ms on the spring, the places 150 | dock | at once | where it goes |
| It is right (F6) | the pill turns sage, then dissolves; the word stays, bold | pill → word | 120 + 300 ms, sign 200 later | success | at once | it is a word of the sentence now |
| It is wrong (F6) | the page lifts it, carries it over the line, sets it down | the wrong place → its own | seen for 260, then 720 ms | – | it stands for 0.7 s, then it is in its place | which way it has to go |
| "Zeigen", said aloud | what was asked leaves, the sentence comes in, then its rule; the three answers once the paper has left their place | – | 150, then 270, the rule from 280 ms on | – | at once | the sentence first, then why |
| It is knocked loose (F6) | the plain word turns bold, becomes a pill and goes down; its letters change if its form does | its place → the foot | 150 + 360 ms | – | at once | "esse" is "essen" where it is alone |
| The deck comes in | its cards, the last one first; each has its word as soon as the card over it is all there | a little lower → its place | 420 ms a card, 60 ms apart | – | at once | one word after the other |
| A sorted word gets its finished form | its article comes, or its ending; on the deck while it flies | "Tisch" → "der Tisch" | 520 ms | – | at once | what its column means for it |
| Another button at the foot (G1) | the one goes as it was, pressed or not; the other comes in its place | – | 300 ms: the one is gone after 120, the other begins after 90 | – | at once | what can be done now |
| The rule has been shown (F8) | "Üben" fills | outline → full | 300 ms | – | at once | now it is your turn |
| Going on (F10) | the sheet with its verdict and rule, and a table under it, as one; right behind it the next page. A task that is asked again stays | page → its dot; where that page ends → its place | 600 ms, both | – | at once | that sentence is done, one more |
| The round ends (F10) | the dots open into the sentences, each behind those before it; then the ring draws itself where they were | dots → list | from 100 ms after the last page began to go; 460 ms each, 70 ms apart | – | at once | these are the sentences of the round |
| A row of the end opens, and closes | its paper grows, the sentence gets its sign, the rule comes; of a table the words leave and the table comes, where each has its place | one row → all it has to say | 420 ms | – | at once | what the rule was in this one |
| Into the exercises, and back (F10) | the words on the paper; the paper and the title stay and go to where the next page has them | the rule's page ↔ the exercise's | 420 ms, the old words gone after 150 | – | at once | the same rule, now you do it |

What is on its way when it gets a new goal (the sheet's edge, the paper in its window) goes
on as fast as it goes: `SettleCurve.going`. On paper longer than its window, what lies over
it goes along with it, and nothing looks different in the very frame an answer lands.

From the last touch until the finished sentence stands and its rule begins to show
itself: at most 1.6 s, whatever the answer (R3). `time_to_sentence_test.dart` holds it
for every kind, right, wrong and "Weiß nicht"; the slowest are the loose word at a wrong
place and a table's last word in a wrong column, 1.53 s. The very last word is at rest
after 1.67 s at most; by that measure a wrong answer took up to 2.8 s at `bf59261`, as it
was shown for 900 ms with its reason first. Now the reason stays beside the finished
sentence and can be read there, for as long as the learner likes.

### Every time, and what it means (F8)

At `bf59261` 83 times were written as numbers in the exercises and their parts, 57 of them
outside the shared classes (`ExerciseTiming`, `StageTiming`, `PressTiming`). Most of them say
where they stand what they mean, and are right there. The trouble was the same thing with two
times. So: one name where the meaning is the same, and everything else keeps its own.

**Merged:**

| What it means | It was, in ms | It is |
|---|---|---|
| Something wrong is seen before it is put right | 260 for the endings, at the table's doors and on the thread, 300 at the deck's; four numbers | `ExerciseTiming.seesWrong`, 260 |
| Answers nobody needs any more go | 300 in the changed sentence, the endings and Wortbau (150 there for a part in use), 150 elsewhere | `ExerciseTiming.leaves`, 150 |
| What came flying becomes a part of what it lies on | 240, twice: a row of its column, the ending of its word | `ExerciseTiming.joins`, 240 |
| Something is said on the sheet | 600 in the table and the deck, 420 elsewhere | `SaidWords`: `ExerciseTiming.words`, 420 |
| A control changes its look | 400 for "Üben", 300 for an answer, by a number of its own | `AppMotion.standard`, 300 |
| A picked sentence lies on the sheet, and its rule begins | 610 + 60; with less motion 110 | `takeIn + rule`, 640; `why`, 120 |
| The longest anyone waits for the finished sentence | a bare 1600 in the changed sentence | `ExerciseTiming.most` |
| A sorted word gets its article or its ending | 900 in the table, 520 on the deck | `ExerciseTiming.turns`, 520 |

**Kept, because each means something of its own** (32 of the 50 that are left; the other 18
belong to the rule's own page, whose scenes play by themselves while nobody waits):

| Where | ms | What it is |
|---|---|---|
| A finger (`InHand.slip`, `ExerciseTiming.touch`) | 250, 350 | A second tap that is a slip: on the same page, and on one that is only coming |
| Table | 240, 90 | The first word waits for half of the paper's way, the next until the middle is free |
| Endings | 620, 640 | One ending rolls away, the other in; the same endings light up together |
| Satzbahn | 650, in a round 1150 | The old sentence is read before a word is knocked out of it |
| | 150 | The new word has begun to drop: the other one leaves. (Not `leaves`: it is needed) |
| | 120, 200 | The word is seen in sage before it becomes a word; its sign comes after that |
| Wortbau | 420 | A wrong part sits there. Longer than `seesWrong`: the learner reads the word it makes, and tries again; nobody waits, it can be taken at once |
| | 260 | It is on its way home before it dims |
| | 330 | Two dots fall onto their letter |
| | 100 or 150, 200, 40, 380 | The whole word: it begins to light, is lit, rests, flies into the sentence |
| | 600 | With less motion it stands instead of flying |
| | 260 | "Weiß nicht": one part after the other |
| Warum? | 320, or 220 where a finger drew the thread; 60 without one | Until light runs along the thread, or the right line draws itself |
| | 420, 480, 240 | The light's way; the letters it reaches dip; a word picked wrongly comes back |
| Changed sentence | 60 at least | A pick is seen, however little time is left |
| Article | 1100 | The noun's drawing, once more after the answer |
| Page turn | 310 | The paper is in its dot |
| Round's end | 100, 70, 460 | The first dot waits for the page; from one to the next; how long each opens |

Between things that come one after another there are three steps, each for its own kind: 45
(parts of one thing, `AppMotion.enterStep`), 60 (cards, `TopicTiming.cardStep`), 70 (tiles
that show a gesture, and the end's sentences: two things that happen to be alike).

## 5. The slices, in order

F1 to F4 and F7 share one sheet, so they are built in one go: else every picture
would change twice. They are committed in the order in which they rest on each
other.

| | Slice | Files | Tests and pictures |
|---|---|---|---|
| 1 | **F4, F7, F1, F2, F3**: the sheet, the verdict on it, the rule in sight | `exercise_page`, `exercise_parts`, `exercise_metrics`, `verdict` (new), `answer_pill`, `edge_fade`, `with_paper`, then the views | `exercise_page_test`, new `verdict_test` (words, signs, contrast, labels of all kinds) and `rule_in_sight_test`; all pictures in `test/exercise`, the answered ones in `test/grammar`, `test/review`, `test/topics`, `test/pieces`, `test/course` |
| 2 | **F6**: the loose word is a bold tile where the answers are | `loose_word_view`, `word_rail`, `rail_painter` | `loose_word_view_test`, `rail_*` pictures |
| 3 | **F5**: each new gesture shows itself once | new `shows_once`, `exercise_page`, `deciding_word_view`, `thread`, `loose_word_view`, `word_parts_view`, `sort_base`, `deck_view`, `endings_view`, the lab; what the phone remembers is read in `main` | new `shows_once_test`, `shows_*.png`, `why_*.png` |
| 4 | **F10a**: the page turn | `page_turn`, `exercise_page`, `exercise_metrics` | `round_test`, `round_swipe_test`, `round_turn_light.png` |
| 5 | **F10b**: the round's end, and the way in | `round_end`, `grammar_card_view`, `showcase_foot`, new `same_paper`, `rule_scene_view` | `round_test`, `grammar_card_test`, `round_end_*.png`, `card_done_light.png` |
| 6 | **G1**: letter keys of 48 pt | `task_views` | `task_views_test`, `write_*` pictures |
| 7 | **F8**: the audit, and one name for what means the same | `exercise_metrics`, views | the audit table above; no picture changes |
| 8 | **F9**: frame timings | new `integration_test/exercise_frames_test.dart` with its driver | a run on the simulator (it proves the test, not the smoothness) |

After each: analyzer, the five test folders, the lab with Marionette, two
recordings with their three weakest points, `PROGRESS.md`, a commit.

## 6. Against the brief

- **R1** no red, no count, no haptic for a miss: the table above. **R3** one curve,
  no bounce, 1.6 s. **R4** a column for it. **R5** the sentence keeps its place.
  **R6** contrast is held by tests for every new colour. **R9** marks, stages and
  judging aren't touched: `Verdict` only reads `Recall`. **R11** nothing new.
- **R12**: the tests that said "a mended sentence turns sage" and "a sort ends with
  a check" held the look F1 is about. They now hold the verdict itself, which is
  more exact; each is listed in `DECISIONS.md`.
- **Done means**: the blind test rests on section 3, the rule at 1.6 on F3, the
  hints on slice 3, the recordings on section 4.
