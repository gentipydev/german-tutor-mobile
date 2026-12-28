# Research: how others show an exercise, its answer and its end

28 December 2026. Looked at for ideas only. Nothing here is copied, and no
picture of another app is in this repo.

**How to find a screen again.** Lazyweb's picture links carry a signed key, so
they stay out of this public repo. A screen is named by its app and its file
name in Lazyweb; a public page stands beside it where there is one.

**Observed or guessed.** Stills don't show movement. Whatever is said about
motion is marked *observed* (a page describes or measures it) or *guessed*.

## What was found, and what wasn't

| App | In Lazyweb | Used instead |
|---|---|---|
| Duolingo | gap fill, word bank, feedback panel, end of a lesson | [its own blog](https://blog.duolingo.com/explain-my-answer-now-free) |
| Babbel, Quizlet, Memrise | only home pages, onboarding and paywalls: no exercise, no feedback, no summary | Babbel's and Quizlet's help pages refuse to be read (403), Memrise's wasn't found (404) |
| Busuu, Clozemaster, Brilliant | nothing (asked twice, in different words) | [Brilliant, described by ScreensDesign](https://screensdesign.com/showcase/brilliant-learn-by-doing) and [ustwo](https://ustwo.com/work/brilliant); Busuu and Clozemaster: pages not readable (403, 404) |
| Lingvist, Mango Languages | nothing | – |
| Headspace, Linear | breathing screens; issue pages: no end of a session | [Linear on its calmer look](https://linear.app/blog/behind-the-latest-design-refresh) |
| Things | listed, but no screen came back | [a design study](https://blakecrosley.com/blog/design-study-things) |
| Elevate, Sololearn, CapWords, Codecademy Go, Murmur, Finch, Craft | one good screen each | – |

## The patterns

### 1. The sentence is the page, and the answer lands in it
Elevate (`t_ - 557.PNG`): one sentence with a filled box for the gap, two big
answers close under it, "I don't know" at the foot, nothing else. Duolingo
(`F8A5BE2B…`): the chosen word stands in the sentence, underlined.
**Why it works.** One thing to read, and the eye doesn't travel: the answer is
where the question was.
**Adapt** (F4): the sentence larger and clearly the heaviest thing, the answers
nearer to it and to the thumb. **Reject** the coloured bubbles, the figure and
its speech bubble: they compete with the sentence.

### 2. The verdict is a word, always in the same place
Duolingo: "Correct!" or "Incorrect" in a panel over the foot
([blog](https://blog.duolingo.com/explain-my-answer-now-free)). Sololearn
(`t_ - 10380.PNG`) and Khan Academy: "Not quite". Cake: "So close"
([ScreensDesign's comparison](https://screensdesign.com/articles/mobile-quiz-wrong-answer-feedback-ux/)).
**Why it works.** Nobody has to work out what a colour means.
**Adapt** (F2): one short word with a shape, on the paper, in every view.
**Reject** the red, the praise after every right answer, the combo bar, and a
panel that slides over the answers: in Sololearn it hides what was chosen.

### 3. A state never speaks through colour alone
[WCAG 1.4.1](https://www.w3.org/WAI/WCAG21/Understanding/use-of-color.html):
colour "is not used as the only visual means of conveying information"; its own
example is an outline that is green for valid and red for invalid.
ScreensDesign's comparison says the same for quizzes: "explicit status text and
icons rather than red and green alone".
**Adapt** (F1): a missed answer differs in word, shape and edge, and only then
in colour. It must hold in a greyscale picture.

### 4. What the learner said stays beside what is right
ABA English labels "Your answer" and "Correct answer". Duolingo's explanation
shows "el niño" as well as the learner's "la niño".
**Why it works.** The difference *is* the lesson.
**Adapt**: this app already strikes the learner's word through under the paper.
Keep it, and give the views that show nothing of the miss (Endings, Change,
Place, the deck) the same mark.

### 5. The why is there at once, not behind a button
Duolingo and Clozemaster put it behind "Explain". Khan Academy offers "Get
help".
**Reject.** One line of rule under the sentence is the point of these pages,
and [Apple's typography page](https://developer.apple.com/design/human-interface-guidelines/typography)
asks for the most important text to stay in place as letters grow. So the rule
must never be the line that is cut (F3).

### 6. Large letters: more lines, one column, and it scrolls
Apple: "as many lines as needed", fewer columns, a stack instead of a row, "keep
text truncation to a minimum".
**Adapt** (F3): the page brings the rule into sight when the answer settles, and
an edge with more behind it fades out instead of being cut.

### 7. A gesture is shown by the thing itself, once
Craft (`t_ - 14469.PNG`): the card to be swiped says so itself, and swiping it
is the lesson. [NN/g](https://www.nngroup.com/articles/mobile-instructional-overlay/):
hints "one-by-one, at the right moment", ultra-short, never several in a row.
[Apple](https://developer.apple.com/design/human-interface-guidelines/gestures):
a custom gesture is discoverable and "not the only way to perform an important
action".
**Adapt** (F5): the real control makes the first part of its own movement, once,
and stops at the first touch. No text over the page. **Reject** the overlays
with "Got it" (Signal, Peek, Four Seasons): one more thing to dismiss, and the
hand learns nothing.

### 8. The end sorts what was practised into two groups
CapWords (`t_ - 13884.PNG`): "Got it!" and "Needs review", with the words
themselves. Codecademy Go (`t_ - 10716.PNG`): a quiet list of topics, a check
on each. Murmur (`cap-lesson-3`): what went well, then one line for next time,
then one button.
**Why it works.** It answers the only two questions there are: what sits, and
what comes back.
**Adapt** (F10). **Reject** the percentage, the ring that counts it, XP, streaks
and "Congratulations" (section 3, rule 1).

### 9. After a miss, the next step is easy to see
A [trial by Carnegie Mellon](https://www.cmu.edu/news/stories/archives/2026/may/design-tweaks-that-keep-students-learning)
with about 160,000 pupils: after a wrong answer, a highlighted "Try an exercise
like this again" kept 9 % more of them going, a sentence of encouragement 2 %,
both together 11 %.
**Adapt**: here a missed exercise already comes back in the same round by itself.
The end says so in words, beside the sentences it is true of. **Reject** the
loud button: this app lets people stop.

### 10. Calm comes from unequal weight
Linear: "not every element of the interface should carry equal visual weight",
"structure should be felt not seen". The study of Things: almost everything is
neutral, and colour is kept for meaning.
**Adapt** (F4, F6): the paper is the one thing with weight; the task line and
the foot recede; one family of controls. Edges stay at 3:1 all the same (rule 6).

### 11. Movement is short, eases out, and can be interrupted
[NN/g](https://www.nngroup.com/articles/animation-duration/), *observed*: about
100 ms for small feedback, 200–300 ms for larger things, up to 400 ms for big
ones; at 500 ms movement starts "to feel like a real drag".
[Apple](https://developer.apple.com/design/human-interface-guidelines/motion):
"brevity and precision", and don't make people "wait for an animation to
complete". Things' check fills, waits a moment, ticks and leaves in about half a
second: *guessed*, the writer rebuilt it and didn't measure it.
**Adapt** (F8, F10): what only confirms or moves on stays under 400 ms.
**Reject** for the one movement that teaches: a sentence that rebuilds itself
may take its 1.3 s, because the eye has to follow the word (rule 2, and at most
1.6 s from the tap by rule 3).

## What this changes in the design

1. A word and a shape for right and missed, in one place on every paper (2, 3).
2. The learner's own answer in every view that hides it today (4).
3. The sentence bigger, the bands smaller, the answers nearer (1, 10).
4. The rule is the last thing to be cut, never the first (5, 6).
5. The control shows its own gesture, once (7).
6. The round's end in two groups, with what comes next in words (8, 9).
7. Confirming and moving on get shorter; only the sentence keeps its time (11).
