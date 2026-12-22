import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/notebook/demo_notebook.dart';
import 'package:german_tutor_mobile/notebook/notebook_api.dart';
import 'package:german_tutor_mobile/notebook/notebook_models.dart';
import 'package:german_tutor_mobile/notebook/notebook_store.dart';
import 'package:german_tutor_mobile/screens/notebook_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/answer_chip.dart';
import 'package:german_tutor_mobile/widgets/notebook/notebook_parts.dart';
import 'package:german_tutor_mobile/widgets/notebook/overview_section.dart';
import 'package:german_tutor_mobile/widgets/notebook/practice_section.dart';
import 'package:german_tutor_mobile/widgets/notebook/transcript_view.dart';
import 'package:german_tutor_mobile/widgets/tutor_character.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

/// A fixed day, so dates and goldens never move.
final _now = DateTime(2026, 12, 9, 18, 30);

/// The demo with a fixed clock; it fails on request, and may answer late.
class _Source implements NotebookSource {
  _Source({
    String level = 'B1',
    int? reviewPolls = 0,
    Duration delay = Duration.zero,
  }) : demo = DemoNotebook(
         level: level,
         reviewPolls: reviewPolls,
         delay: delay,
         clock: () => _now,
       );

  final DemoNotebook demo;
  ApiException? failing;

  Future<T> _ask<T>(Future<T> Function() answer) async {
    if (failing case final e?) throw e;
    return answer();
  }

  @override
  Future<NotebookOverview> overview() => _ask(demo.overview);
  @override
  Future<WordPage> words({String? before, bool savedOnly = false}) =>
      _ask(() => demo.words(before: before, savedOnly: savedOnly));
  @override
  Future<Practice> practice() => _ask(demo.practice);
  @override
  Future<ConversationPage> conversations({String? before}) =>
      _ask(() => demo.conversations(before: before));
  @override
  Future<ConversationDetail> conversation(String id) =>
      _ask(() => demo.conversation(id));
  @override
  void close() {}
}

/// The demo, except one conversation is gone by the time it's opened.
class _Gone extends _Source {
  _Gone() : super(reviewPolls: 1000);

  @override
  Future<ConversationDetail> conversation(String id) => id == 'demo-kurz'
      ? Future.error(const ApiException(ApiFailure.notFound))
      : super.conversation(id);
}

/// The demo, with the lines of its conversations forgotten, as a backend with
/// KEEP_TRANSCRIPTS_DAYS answers: no turns, and no correction placed in one.
class _Forgotten extends _Source {
  _Forgotten({super.level});

  @override
  Future<ConversationDetail> conversation(String id) async {
    final talk = await super.conversation(id);
    return ConversationDetail(
      id: talk.id,
      startedAt: talk.startedAt,
      minutes: talk.minutes,
      status: talk.status,
      recapDe: talk.recapDe,
      recapEn: talk.recapEn,
      marks: [
        for (final m in talk.marks)
          CorrectionMark(
            turnSeq: m.turnSeq,
            said: m.said,
            correct: m.correct,
            key: m.key,
            labelDe: m.labelDe,
            descriptionDe: m.descriptionDe,
            descriptionEn: m.descriptionEn,
            tutorCorrected: m.tutorCorrected,
          ),
      ],
      words: talk.words,
      tutor: talk.tutor,
    );
  }
}

/// The demo, except its words are these: one that came with a topic the
/// learner finished, one of a topic that she saved, one the tutor taught
/// that belongs to a topic too, and one of a topic without a title (the
/// polish of 2026-12-17).
class _TopicWords extends _Source {
  _TopicWords({super.level});

  static Map<String, dynamic> _word(
    int id,
    String lemma,
    String source, {
    String? title,
    bool saved = false,
  }) => {
    'id': id,
    'lemma': lemma,
    'article': 'die',
    'pos': 'noun',
    'gloss': 'word $id',
    'source': source,
    'topic_title': ?title,
    'saved': saved,
    'saved_at': saved ? '2026-12-08T09:00:00' : null,
    'times_seen': 1,
    'first_seen_at': '2026-12-06T09:00:00',
    'last_seen_at': '2026-12-06T09:00:00',
  };

  @override
  Future<WordPage> words({String? before, bool savedOnly = false}) =>
      _ask(() async {
        final all = [
          _word(1, 'Kasse', 'topic', title: 'Im Supermarkt'),
          _word(2, 'Tüte', 'topic', title: 'Im Supermarkt', saved: true),
          _word(3, 'Brezel', 'taught', title: 'Beim Bäcker'),
          _word(4, 'Quittung', 'topic'),
        ];
        return WordPage.fromJson({
          'items': [
            for (final w in all)
              if (!savedOnly || w['saved'] == true) w,
          ],
          'next': null,
        });
      });
}

class _Page {
  _Page(this.presence, this.store, this.closed);

  final TutorPresence presence;
  final NotebookStore store;
  final List<int> closed;
}

Future<_Page> _open(
  WidgetTester tester, {
  _Source? source,
  Size size = const Size(390, 844),
  double textScale = 1,
  ThemeData? theme,
  bool reduceMotion = false,
  TutorMood? handedOver = TutorMood.attentive,
  NotebookSection section = NotebookSection.overview,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  addTearDown(tester.view.reset);
  final presence = TutorPresence()..handedOverMood = handedOver;
  final store = NotebookStore(source ?? _Source(), ownerId: 'mia');
  store.select(section);
  final closed = <int>[];
  addTearDown(() {
    store.dispose();
    presence.dispose();
  });
  await tester.pumpWidget(
    MaterialApp(
      theme: theme ?? AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: NotebookScreen(
        presence: presence,
        store: store,
        onClose: () => closed.add(1),
        now: _now,
      ),
    ),
  );
  return _Page(presence, store, closed);
}

/// Through the entrance and the carried mood.
Future<void> _settle(WidgetTester tester) async {
  for (var t = 0; t < 1200; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

TutorCharacter _face(WidgetTester tester) =>
    tester.widget<TutorCharacter>(find.byType(TutorCharacter));

Finder _chip(String label) =>
    find.byWidgetPredicate((w) => w is AnswerChip && w.text == label);

Future<void> _section(WidgetTester tester, String label) async {
  // At large text the chips scroll sideways.
  await tester.ensureVisible(_chip(label));
  await tester.pump();
  await tester.tap(_chip(label));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
}

/// The part's own list (the band's vertical one), scrolled until [finder]
/// shows: the band under him is short, and lists build what shows.
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final lists = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  await tester.scrollUntilVisible(finder, 60, scrollable: lists.last);
  await tester.pump();
}

void main() {
  testWidgets(
    'Überblick: the recap, the numbers, what was mastered, what is next',
    (tester) async {
      await _open(tester);
      await _settle(tester);
      expect(find.text('Letztes Gespräch · heute'), findsOneWidget);
      expect(
        find.textContaining('Wir haben über deine Reise nach Hamburg'),
        findsOneWidget,
      );
      for (final label in ['Gespräche', 'Minuten', 'Wörter', 'Geschafft']) {
        expect(find.text(label), findsWidgets);
      }
      await _scrollTo(tester, find.text('Geschafft: Verb an Position 2'));
      await _scrollTo(tester, find.text('Als Nächstes'));
      expect(find.text('Perfekt: sein oder haben?'), findsOneWidget);
      // B1: no English help.
      expect(find.byType(HelpLine), findsNothing);
      expect(find.text('Overview'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets('A1: an English help line under each German one', (tester) async {
    await _open(tester, source: _Source(level: 'A1'));
    await _settle(tester);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Last conversation · today'), findsOneWidget);
    expect(find.textContaining('We talked about Hamburg'), findsOneWidget);
    await _scrollTo(tester, find.text('Mastered: Verb an Position 2'));
    await _scrollTo(tester, find.text('Up next'));
    await _section(tester, 'Wörter');
    expect(find.text('Your words'), findsOneWidget);
    expect(find.text('All · Saved'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
    'Wörter: newest first, articles in colour, new and saved words; a '
    'tap shows how a word came',
    (tester) async {
      await _open(tester, section: NotebookSection.words);
      await _settle(tester);
      expect(find.text('Fischbrötchen'), findsOneWidget);
      expect(find.text('Neu'), findsNWidgets(3));
      expect(find.text('das'), findsWidgets);
      expect(find.byIcon(Icons.bookmark_rounded), findsWidgets);
      await _scrollTo(tester, find.text('Termin'));
      await tester.tap(find.text('Termin'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Nico hat es erklärt · vor 3 Tagen'), findsOneWidget);
      expect(find.text('2× begegnet'), findsOneWidget);
      // Only the saved ones.
      await tester.ensureVisible(_chip('Gemerkt'));
      await tester.tap(_chip('Gemerkt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Fischbrötchen'), findsNothing);
      expect(find.text('Brötchen'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
    },
  );

  // (The polish of 2026-12-17: a finished topic's words come into the
  // notebook by themselves, and an opened row says which topic.)
  testWidgets(
    'Wörter: a word that came with a topic says "Aus dem Thema: …"; a '
    'saved or taught one of a topic says so as well',
    (tester) async {
      await _open(
        tester,
        source: _TopicWords(),
        section: NotebookSection.words,
      );
      await _settle(tester);
      Future<void> open(String lemma) async {
        await _scrollTo(tester, find.text(lemma));
        await tester.tap(find.text(lemma));
        await tester.pump(const Duration(milliseconds: 400));
      }

      // Closed rows say nothing of where a word came from.
      expect(find.textContaining('Thema'), findsNothing);

      await open('Kasse');
      expect(
        find.text('Aus dem Thema: Im Supermarkt · vor 3 Tagen'),
        findsOneWidget,
      );
      expect(find.textContaining('erklärt'), findsNothing);
      await open('Kasse'); // closed again

      await open('Tüte');
      expect(find.text('Gemerkt · gestern'), findsOneWidget);
      expect(find.text('Aus dem Thema: Im Supermarkt'), findsOneWidget);
      await open('Tüte');

      await open('Brezel');
      expect(find.text('Nico hat es erklärt · vor 3 Tagen'), findsOneWidget);
      expect(find.text('Aus dem Thema: Beim Bäcker'), findsOneWidget);
      await open('Brezel');

      await open('Quittung');
      expect(find.text('Aus einem Thema · vor 3 Tagen'), findsOneWidget);
      // B1: no English under any of it.
      expect(find.textContaining('From'), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets('Wörter, A1: "From the topic: …" under the German line', (
    tester,
  ) async {
    await _open(
      tester,
      source: _TopicWords(level: 'A1'),
      section: NotebookSection.words,
    );
    await _settle(tester);
    await _scrollTo(tester, find.text('Kasse'));
    await tester.tap(find.text('Kasse'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.text('Aus dem Thema: Im Supermarkt · vor 3 Tagen'),
      findsOneWidget,
    );
    expect(
      find.text('From the topic: Im Supermarkt · 3 days ago'),
      findsOneWidget,
    );
    await _scrollTo(tester, find.text('Quittung'));
    await tester.tap(find.text('Quittung'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('From a topic · 3 days ago'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('Üben: three groups; a card opens what it is about; never red', (
    tester,
  ) async {
    await _open(tester, section: NotebookSection.practice);
    await _settle(tester);
    expect(find.text('Üben wir gerade'), findsOneWidget);
    expect(find.text('Ich bin nach Hamburg gefahren'), findsOneWidget);
    await tester.tap(find.text('Perfekt: sein oder haben?'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Bewegung und Veränderung'), findsOneWidget);
    expect(find.text('Wir sind spät aufgestanden'), findsOneWidget);
    await _scrollTo(tester, find.text('5× in 2 Gesprächen'));
    await _scrollTo(tester, find.text('Wird besser'));
    await _scrollTo(tester, find.text('noch 1 Gespräch bis Geschafft'));
    await _scrollTo(tester, find.text('Geschafft'));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('A0: no practice cards, and a word on what comes first', (
    tester,
  ) async {
    await _open(
      tester,
      source: _Source(level: 'A0'),
      section: NotebookSection.practice,
    );
    await _settle(tester);
    expect(find.text(PracticeSection.emptyA0), findsOneWidget);
    expect(find.text(PracticeSection.emptyA0En), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets(
    'before the first conversation: what will come, and a way back to '
    'Nico',
    (tester) async {
      final page = await _open(tester, source: _Source(level: 'EMPTY'));
      await _settle(tester);
      expect(find.text(OverviewSection.firstRun), findsOneWidget);
      await tester.tap(find.text(OverviewSection.talk));
      for (var t = 0; t < 600; t += 16) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(page.closed, [1]);
    },
  );

  testWidgets(
    'loading breathes quietly; a failure says so in the band and tries '
    'again',
    (tester) async {
      final source = _Source()
        ..failing = const ApiException(ApiFailure.offline);
      await _open(tester, source: source);
      await tester.pump();
      expect(find.text(NotebookErrorLine.text), findsOneWidget);
      expect(find.text(NotebookErrorLine.retry), findsOneWidget);
      source.failing = null;
      await tester.tap(find.text(NotebookErrorLine.retry));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text(NotebookErrorLine.text), findsNothing);
      expect(find.textContaining('Wir haben über deine Reise'), findsOneWidget);
      // Loaded before, then failing: what's there stays, with a quiet line.
      source.failing = const ApiException(ApiFailure.server);
      await _refresh(tester);
      expect(find.textContaining('Wir haben über deine Reise'), findsOneWidget);
      expect(find.text(NotebookErrorLine.text), findsOneWidget);
      expect(find.text(NotebookErrorLine.retry), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets('a slow answer shows placeholders, never a spinner', (
    tester,
  ) async {
    await _open(tester, source: _Source(delay: const Duration(seconds: 1)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NotebookPlaceholders), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(NotebookPlaceholders), findsNothing);
    await tester.pump(const Duration(seconds: 4));
  });

  group('Nico', () {
    testWidgets(
      'keeps the mood he came with for a second, eyes on the learner, '
      'then rests',
      (tester) async {
        final page = await _open(tester);
        await tester.pump();
        expect(_face(tester).mood, TutorMood.attentive);
        expect(_face(tester).calm, isTrue);
        expect(_face(tester).handingOver, isTrue);
        expect(page.presence.look.natural, isTrue);
        expect(page.presence.look.autoGlances, isFalse);
        await tester.pump(const Duration(milliseconds: 1100));
        expect(_face(tester).mood, TutorMood.neutral);
        expect(_face(tester).handingOver, isFalse);
        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets('is proud of what was just mastered, once per app run', (
      tester,
    ) async {
      final page = await _open(tester);
      final moods = <TutorMood>[];
      for (var t = 0; t < 2600; t += 100) {
        await tester.pump(const Duration(milliseconds: 100));
        moods.add(_face(tester).mood);
      }
      expect(moods, contains(TutorMood.proud));
      expect(page.store.celebrated, isTrue);
      await tester.pump(const Duration(seconds: 4));
      expect(_face(tester).mood, TutorMood.neutral);
      // Back on the overview later in the run: not again.
      await _section(tester, 'Wörter');
      await _section(tester, 'Überblick');
      for (var t = 0; t < 3000; t += 100) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(_face(tester).mood, isNot(TutorMood.proud));
      }
    });

    testWidgets('flashes his brows at new words, once a visit', (tester) async {
      await _open(tester);
      await _settle(tester);
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      await tester.pump(const Duration(seconds: 4)); // past proud
      await _section(tester, 'Wörter');
      expect(gestures, [TutorGesture.browFlash]);
      await _section(tester, 'Üben');
      await tester.pump(const Duration(seconds: 2));
      await _section(tester, 'Wörter');
      expect(gestures, [TutorGesture.browFlash]);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets(
      'a card\'s group sets his face: attentive, encouraging, and a nod '
      'for one mastered',
      (tester) async {
        await _open(tester, section: NotebookSection.practice);
        await _settle(tester);
        final gestures = <TutorGesture>[];
        final sub = _face(tester).gestures!.listen(gestures.add);
        addTearDown(sub.cancel);
        await tester.tap(find.text('Perfekt: sein oder haben?'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(_face(tester).mood, TutorMood.attentive);
        await tester.pump(const Duration(seconds: 3));
        expect(_face(tester).mood, TutorMood.neutral);
        await _scrollTo(tester, find.text('Trennbare Verben'));
        await tester.tap(find.text('Trennbare Verben'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(_face(tester).mood, TutorMood.encouraging);
        await tester.pump(const Duration(seconds: 3));
        await _scrollTo(tester, find.text('Verb an Position 2'));
        await tester.tap(find.text('Verb an Position 2'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(_face(tester).mood, TutorMood.encouraging);
        expect(gestures, [TutorGesture.nod]);
        expect(gestures, isNot(contains(TutorGesture.wink)));
        await tester.pump(const Duration(seconds: 4));
      },
    );

    testWidgets('nods as a recap arrives while the notebook shows', (
      tester,
    ) async {
      final page = await _open(tester, source: _Source(reviewPolls: 1));
      await tester.pump();
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      expect(find.text(OverviewSection.writing), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.textContaining('Wir haben über deine Reise'), findsOneWidget);
      expect(gestures, contains(TutorGesture.nod));
      expect(page.store.overview.data!.reviewing, isFalse);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('with reduce motion: no entrance, no gestures, no proud', (
      tester,
    ) async {
      final page = await _open(tester, reduceMotion: true);
      await tester.pump();
      final gestures = <TutorGesture>[];
      final sub = _face(tester).gestures!.listen(gestures.add);
      addTearDown(sub.cancel);
      await tester.pump(const Duration(seconds: 4));
      expect(page.store.celebrated, isFalse);
      await _section(tester, 'Wörter');
      await tester.pump(const Duration(seconds: 2));
      expect(gestures, isEmpty);
    });
  });

  group('Gespräche', () {
    testWidgets('rows: the day and minutes, the recap\'s first sentence, what '
        'it brought; one still being reviewed says so; more as it scrolls', (
      tester,
    ) async {
      await _open(
        tester,
        source: _Source(reviewPolls: 1000),
        section: NotebookSection.conversations,
      );
      await _settle(tester);
      expect(find.text('Heute · 14 Min.'), findsOneWidget);
      expect(find.text('Nico schaut noch drüber …'), findsOneWidget);
      expect(find.text('Gestern · 11 Min.'), findsOneWidget);
      expect(
        find.text(
          'Du hast von deinem Termin beim Arzt erzählt und wie du mit der '
          'Bahn hingefahren bist.',
        ),
        findsOneWidget,
      );
      expect(find.text('3 neue Wörter · 1 Korrektur'), findsOneWidget);
      // The demo's pages hold four: the last two come as the list scrolls.
      await _scrollTo(tester, find.text('Am 30. Oktober · 12 Min.'));
      await tester.pump(const Duration(seconds: 4));
      final store = tester
          .widget<NotebookScreen>(find.byType(NotebookScreen))
          .store;
      store.hide();
    });

    testWidgets('a conversation: its lines, the corrections marked where they '
        'were said, one not found shown under its line, the words at the end', (
      tester,
    ) async {
      await _open(tester, section: NotebookSection.conversations);
      await _settle(tester);
      await tester.tap(find.text('Heute · 14 Min.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('‹ Zurück'), findsOneWidget);
      expect(find.text('Nico'), findsWidgets);
      await _scrollTo(
        tester,
        find.text('Hallo Nico! Ich habe nach Hamburg gefahren.'),
      );
      expect(find.text('Mia'), findsWidgets);
      // The marked words, in the correction colour.
      final line = tester.widget<RichText>(
        find.byWidgetPredicate(
          (w) =>
              w is RichText &&
              w.text.toPlainText() ==
                  'Hallo Nico! Ich habe nach Hamburg gefahren.',
        ),
      );
      final marked = <String>[];
      line.text.visitChildren((span) {
        if (span is TextSpan && span.style?.backgroundColor != null) {
          marked.add(span.text!);
        }
        return true;
      });
      expect(marked, ['Ich habe nach Hamburg gefahren']);
      // A tap on them opens what it is about, and that Nico recast it.
      await tester.tapOnText(
        find.textRange.ofSubstring('Hamburg gefahren').first,
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ich bin nach Hamburg gefahren'), findsOneWidget);
      expect(find.text(ConversationView.recast), findsOneWidget);
      // Not found in its line: under it, both forms.
      await _scrollTo(tester, find.text('wir sind aufgestanden'));
      expect(find.text('wir haben aufgestanden'), findsOneWidget);
      // Found across Nico's "Mhm", in the exchange's second line.
      await _scrollTo(tester, find.text('Mit meine Freundin, sie wohnt dort.'));
      await _scrollTo(tester, find.text(ConversationView.wordsTitle));
      await _scrollTo(tester, find.text('Fischbrötchen'));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('one whose lines are forgotten says so, and keeps its '
        'corrections and words', (tester) async {
      await _open(
        tester,
        source: _Forgotten(level: 'A1'),
        section: NotebookSection.conversations,
      );
      await _settle(tester);
      await tester.tap(find.text('Heute · 14 Min.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(ConversationView.forgotten), findsOneWidget);
      expect(find.text(ConversationView.forgottenEn), findsOneWidget);
      expect(find.textContaining('Hallo Nico!'), findsNothing);
      await _scrollTo(tester, find.text('Ich bin nach Hamburg gefahren'));
      expect(find.text('Ich habe nach Hamburg gefahren'), findsOneWidget);
      await _scrollTo(tester, find.text(ConversationView.wordsTitle));
      await _scrollTo(tester, find.text('Fischbrötchen'));
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('one with its lines says nothing of the kind', (tester) async {
      await _open(tester, section: NotebookSection.conversations);
      await _settle(tester);
      await tester.tap(find.text('Heute · 14 Min.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(ConversationView.forgotten), findsNothing);
      await tester.pump(const Duration(seconds: 4));
    });

    testWidgets('one that is gone closes again, and the list refreshes', (
      tester,
    ) async {
      final page = await _open(
        tester,
        source: _Gone(),
        section: NotebookSection.conversations,
      );
      await _settle(tester);
      await tester.tap(find.text('Vorgestern · 2 Min.'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      expect(find.text('‹ Zurück'), findsNothing);
      expect(find.text('Heute · 14 Min.'), findsOneWidget);
      page.store.hide();
      await tester.pump(const Duration(seconds: 4));
    });

    for (final size in const [Size(375, 667), Size(440, 956)]) {
      testWidgets('a long conversation scrolls and fits at large text '
          '(${size.width.round()}×${size.height.round()}, text ×2.0)', (
        tester,
      ) async {
        await _open(
          tester,
          source: _Source(level: 'A1'),
          section: NotebookSection.conversations,
          size: size,
          textScale: 2,
        );
        await _settle(tester);
        await tester.tap(find.text('Heute · 14 Min.'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await _scrollTo(
          tester,
          find.text('Ein Brötchen mit Fisch. Typisch für Hamburg!'),
        );
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(seconds: 4));
      });
    }
  });

  group('fits', () {
    for (final size in const [Size(375, 667), Size(390, 844), Size(440, 956)]) {
      for (final textScale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'every part at ${size.width.round()}×${size.height.round()}, '
          'text ×$textScale',
          (tester) async {
            await _open(
              tester,
              source: _Source(level: 'A1'),
              size: size,
              textScale: textScale,
            );
            await _settle(tester);
            expect(tester.takeException(), isNull);
            for (final label in ['Wörter', 'Üben', 'Gespräche', 'Überblick']) {
              await _section(tester, label);
              expect(tester.takeException(), isNull, reason: label);
            }
            await tester.pump(const Duration(seconds: 4));
          },
        );
      }
    }
  });

  test('nothing in the notebook is red', () {
    final files = [
      File('lib/screens/notebook_screen.dart'),
      ...Directory('lib/widgets/notebook').listSync().whereType<File>(),
    ];
    for (final file in files) {
      final text = file.readAsStringSync();
      for (final red in [
        'colors.error',
        'colorScheme.error',
        'errorContainer',
        'Colors.red',
        'Colors.redAccent',
      ]) {
        expect(text.contains(red), isFalse, reason: '${file.path}: $red');
      }
    }
  });

  for (final (name, theme) in [
    ('light', AppTheme.light),
    ('dark', AppTheme.dark),
  ]) {
    for (final section in NotebookSection.values) {
      testWidgets('golden: ${section.name}, $name', (tester) async {
        await _open(
          tester,
          section: section,
          theme: theme,
          handedOver: null,
          size: const Size(390, 844),
        );
        await _settle(tester);
        await tester.pump(const Duration(seconds: 4));
        await expectLater(
          find.byType(NotebookScreen),
          matchesGoldenFile('goldens/notebook_${section.name}_$name.png'),
        );
      });
    }
  }
}

Future<void> _refresh(WidgetTester tester) async {
  final store = tester
      .widget<NotebookScreen>(find.byType(NotebookScreen))
      .store;
  await store.refresh();
  await tester.pump();
}
