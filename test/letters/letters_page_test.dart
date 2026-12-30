import 'dart:ui' show SemanticsAction;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_words.dart';
import 'package:german_tutor_mobile/data/learner_repository.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/letters/letters_page.dart';
import 'package:german_tutor_mobile/letters/letters_place.dart';
import 'package:german_tutor_mobile/letters/letters_words.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';

import '../places/fake_host.dart';
import '../widgets/how_visible.dart';
import 'letters_harness.dart';

/// The exam letter's page, alone. (Without the phone's store: the desk's and
/// the whole app's tests have it.)
void main() {
  late LettersBackend backend;
  late FakeHost host;
  late DateTime time;
  var closed = 0;

  setUp(() {
    backend = LettersBackend();
    host = FakeHost(api: backend.api(), now: now);
    time = now;
    closed = 0;
  });

  Widget page() =>
      LettersPage(host: host, close: () => closed++, clock: () => time);

  Future<void> tap(WidgetTester tester, String text, {int at = 0}) async {
    final found = find.text(text).at(at);
    await tester.ensureVisible(found);
    await tester.pump();
    await tester.tap(found);
    await settle(tester);
  }

  /// The timers of the page end with it, and those of a letter that waits
  /// once it has gone.
  Future<void> leave(WidgetTester tester) async {
    backend.reachable = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  }

  Future<void> begin(WidgetTester tester) async {
    await tap(tester, LetterWords.begin.de);
    await tap(tester, ChatWords.agree.de);
  }

  Future<void> write(WidgetTester tester, [String text = written]) async {
    await begin(tester);
    await tap(tester, LetterWords.take.de);
    await tester.enterText(find.byType(TextField), text);
    await settle(tester);
  }

  testWidgets('asks before the first letter; without a yes none begins', (
    tester,
  ) async {
    await show(tester, page());
    expect(onPage(tester), contains('Ein Brief ist noch frei.'));
    await tap(tester, LetterWords.begin.de);
    expect(find.text(LetterWords.anAi.de), findsOneWidget);
    await tap(tester, ChatWords.later.de);
    expect(find.text(LetterWords.choose.de), findsNothing);
    expect(find.text(LetterWords.begin.de), findsOneWidget);
    await begin(tester);
    expect(find.text(LetterWords.choose.de), findsOneWidget);
    expect(find.text('Noch 30 Minuten'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('one page after the other', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light, home: page()));
    await settle(tester);
    await tester.tap(find.text(LetterWords.begin.de));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(ChatWords.agree.de));
    await tester.pump();
    await expectOneAfterTheOther(
      tester,
      before: LetterWords.begin.de,
      after: LetterWords.choose.de,
    );
    await leave(tester);
  });

  testWidgets('the page to write on helps with nothing', (tester) async {
    await show(tester, page());
    await write(tester);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.autocorrect, isFalse);
    expect(field.enableSuggestions, isFalse);
    expect(field.enableIMEPersonalizedLearning, isFalse);
    expect(field.spellCheckConfiguration?.spellCheckEnabled, isFalse);
    expect(field.textCapitalization, TextCapitalization.none);
    expect(field.smartQuotesType, SmartQuotesType.disabled);
    // The task's four points stay in view, also over the keyboard.
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    await settle(tester);
    final sheet = tester.getTopLeft(find.byType(TextField)).dy;
    for (final point in course['points']! as List) {
      expect(find.text('$point').hitTestable(), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('$point')).dy,
        lessThan(sheet - 12),
      );
    }
    expect(find.text('34 Wörter'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('as the page opens, the whole task is in view', (tester) async {
    // (With the way back to the other one, on a usual and on a small phone.)
    for (final (size, edges) in const [
      (Size(402, 874), FakeViewPadding(top: 62 * 3, bottom: 34 * 3)),
      (Size(375, 667), FakeViewPadding(top: 20 * 3)),
    ]) {
      await show(tester, page(), size: size);
      tester.view.padding = edges;
      await begin(tester);
      await tap(tester, LetterWords.take.de);
      final sheet = tester.getTopLeft(find.byType(TextField)).dy;
      final other = find.text(LetterWords.other.de);
      expect(other.hitTestable(), findsOneWidget, reason: '$size');
      expect(tester.getBottomLeft(other).dy, lessThan(sheet), reason: '$size');
      expect(tester.getSize(find.byType(TextField)).height, greaterThan(150));
      await tap(tester, LetterWords.other.de);
      expect(find.text(LetterWords.choose.de), findsOneWidget);
      await leave(tester);
    }
  });

  testWidgets('the clock runs, and at its end only handing in is left', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester);
    time = now.add(const Duration(minutes: 22, seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Noch 8 Minuten'), findsOneWidget);
    time = now.add(const Duration(minutes: 30));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(LetterWords.timeOver.de), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    await tap(tester, LetterWords.handIn.de);
    expect(backend.handedIn, hasLength(1));
    await leave(tester);
  });

  testWidgets('the time over in the middle of a sentence: said by the button', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester);
    expect(find.text('34 Wörter'), findsOneWidget);
    time = now.add(const Duration(minutes: 30));
    await tester.enterText(find.byType(TextField), '$written und');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(LetterWords.onlyHandIn.de), findsOneWidget);
    expect(find.text('34 Wörter'), findsNothing);
    // The letter is what the page shows, to the last word.
    await tap(tester, LetterWords.handIn.de);
    expect(backend.handedIn.single.$2['text'], '$written und');
    await leave(tester);
  });

  testWidgets('the time over before a task was chosen: begin again', (
    tester,
  ) async {
    await show(tester, page());
    await begin(tester);
    expect(find.text(LetterWords.take.de), findsNWidgets(2));
    time = now.add(const Duration(minutes: 31));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(LetterWords.take.de), findsNothing);
    await tap(tester, LetterWords.anew.de);
    expect(find.text(LetterWords.begin.de), findsOneWidget);
    await leave(tester);
  });

  testWidgets('the time over in the tasks: only what is long enough opens', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text(LetterWords.take.de), findsNWidgets(2));
    time = now.add(const Duration(minutes: 31));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(LetterWords.anew.de), findsNothing);
    await tap(tester, LetterWords.take.de);
    await tap(tester, LetterWords.handIn.de);
    expect(backend.handedIn.single.$2['task'], 'kurs');
    await leave(tester);
  });

  testWidgets('no more goes in than can be marked, so it can be handed in', (
    tester,
  ) async {
    backend.maxChars = 60;
    await show(tester, page());
    const most = 'Hallo Frau Berger, ich kann am Montag nicht kommen. Mein Bu';
    await write(tester, most);
    expect(find.text('11 Wörter'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '${most}s');
    await settle(tester);
    expect(find.text(LetterWords.full.de), findsOneWidget);
    await tester.enterText(find.byType(TextField), '${most}s fährt nicht.');
    await settle(tester);
    expect(find.text('${most}s'), findsOneWidget);
    // Less is always possible.
    await tester.enterText(find.byType(TextField), most);
    await settle(tester);
    expect(find.text(LetterWords.full.de), findsNothing);
    await tester.enterText(find.byType(TextField), '${most}s');
    time = now.add(const Duration(minutes: 30));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tap(tester, LetterWords.handIn.de);
    expect(backend.handedIn.single.$2['text'], '${most}s');
    await leave(tester);
  });

  testWidgets('one that is too long already can be made shorter', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester, '$written $written');
    // (The backend takes less than it did when this was written.)
    backend.maxChars = 60;
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(find.text(LetterWords.full.de), findsOneWidget);
    await tester.enterText(find.byType(TextField), written);
    await settle(tester);
    expect(find.text(written), findsOneWidget);
    await leave(tester);
  });

  testWidgets('the time over with too few words: begin again, it is free', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester, 'Hallo Frau Berger');
    time = now.add(const Duration(minutes: 30));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(LetterWords.tooShort(10).de), findsOneWidget);
    await tap(tester, LetterWords.anew.de);
    expect(find.text(LetterWords.begin.de), findsOneWidget);
    expect(backend.handedIn, isEmpty);
    await leave(tester);
  });

  testWidgets('handed in once they are sure; the result with all its parts', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester);
    await tap(tester, LetterWords.handIn.de);
    expect(find.text(LetterWords.reallyHandIn.de), findsOneWidget);
    await tap(tester, LetterWords.writeOn.de);
    expect(backend.handedIn, isEmpty);
    await tap(tester, LetterWords.handIn.de);
    await tap(tester, LetterWords.handIn.de);
    expect(backend.handedIn.single.$2['text'], written);
    expect(find.text(LetterWords.marking.de), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    final says = onPage(tester);
    for (final part in [
      '12 von 20 Punkten',
      'ungefähr A2',
      LetterWords.means(12).de,
      'Aufgabenbewältigung',
      '4 von 5',
      'Kommunikative Gestaltung',
      '„Am Montag ich habe einen Termin mit mein Sohn.“',
      'Am Montag habe ich einen Termin mit meinem Sohn.',
      'wann Sie wieder da sind',
      'fehlt',
      LetterWords.nextReview.de,
      LetterWords.ours.de,
    ]) {
      expect(says, contains(part));
    }
    expect(says.toLowerCase(), isNot(contains('bestanden')));
    await tap(tester, 'Das Verb steht an Position 2');
    expect(host.opened, ['grammar/verb_second']);

    // Back is to the start, where it stands in the list; none is left.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(closed, 0);
    expect(find.text('An Frau Berger'), findsOneWidget);
    expect(find.text(LetterWords.left(0).de), findsOneWidget);
    expect(find.text(LetterWords.begin.de), findsNothing);
    await leave(tester);
  });

  testWidgets('a tap on a mistake shows how it is right', (tester) async {
    backend
      ..letters = [LettersBackend.brief('marked')]
      ..way = ['marked'];
    await show(tester, page());
    await tap(tester, 'An Frau Berger');
    final text = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText() == written,
    );
    await tester.ensureVisible(text);
    await tester.pump();
    final render = tester.renderObject(text) as dynamic;
    final at = written.indexOf('mein Sohn') + 2;
    final Offset spot =
        render.getOffsetForCaret(TextPosition(offset: at), Rect.zero) as Offset;
    await tester.tapAt(tester.getTopLeft(text) + spot + const Offset(2, 10));
    await settle(tester);
    expect(find.text('meinem Sohn'), findsOneWidget);
    expect(find.text('Dativ nach „mit“'), findsOneWidget);
    await leave(tester);
  });

  /// Handed in without a connection, as far as the page is then.
  Future<void> notSent(WidgetTester tester) async {
    await write(tester);
    await tap(tester, LetterWords.handIn.de);
    backend.reachable = false;
    await tap(tester, LetterWords.handIn.de);
    // (Not "being marked": it isn't even there.)
    expect(find.text(LetterWords.sending.de), findsOneWidget);
    expect(find.text(LetterWords.takes.de), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text(LetterWords.waits.de), findsOneWidget);
    expect(find.text(written), findsOneWidget);
  }

  testWidgets('a line that breaks: it is on the phone and goes by itself', (
    tester,
  ) async {
    await show(tester, page());
    await notSent(tester);
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(find.text(LetterWords.waits.de), findsOneWidget);
    backend.reachable = true;
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(find.text(LetterWords.marking.de), findsOneWidget);
    expect(find.text(LetterWords.takes.de), findsOneWidget);
    expect(backend.handedIn, hasLength(1));
    await leave(tester);
  });

  testWidgets('the page closed meanwhile: it goes all the same', (
    tester,
  ) async {
    await show(tester, page());
    await write(tester);
    backend.reachable = false;
    await tap(tester, LetterWords.handIn.de);
    await tap(tester, LetterWords.handIn.de);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text(LetterWords.waits.de), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    backend.reachable = true;
    await tester.pump(const Duration(seconds: 40));
    expect(backend.handedIn, hasLength(1));
    // (No timer of the desk is left: the test would say so.)
  });

  testWidgets('with a tap, or back in the app, it goes at once', (
    tester,
  ) async {
    for (final comesBack in [false, true]) {
      backend
        ..reachable = true
        ..handedIn.clear();
      await show(tester, page());
      await notSent(tester);
      backend.reachable = true;
      if (comesBack) {
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
        }
        await settle(tester);
      } else {
        await tap(tester, LetterWords.sendAgain.de);
      }
      expect(find.text(LetterWords.marking.de), findsOneWidget);
      expect(backend.handedIn, hasLength(1));
      await leave(tester);
    }
  });

  testWidgets('put away on its way: nothing is said about what it costs', (
    tester,
  ) async {
    await show(tester, page());
    await notSent(tester);
    await tap(tester, LetterWords.drop.de);
    expect(find.text(LetterWords.reallyDropHere.de), findsOneWidget);
    expect(find.text(LetterWords.reallyDrop.de), findsNothing);
    await tap(tester, LetterWords.yesDrop.de);
    expect(find.text(LetterWords.begin.de), findsOneWidget);
    await leave(tester);
  });

  test('never a verdict: it says what the sum means in the exam', () {
    for (var points = 1; points <= 20; points++) {
      final says = LetterWords.means(points.toDouble());
      expect(says.de.toLowerCase(), contains('in der prüfung'));
      expect(says.en.toLowerCase(), contains('in the exam'));
      expect(says.de, isNot(matches(RegExp('bestanden|geschafft'))));
    }
    expect(LetterWords.means(0).de, contains('keine Punkte'));
    expect(LetterWords.means(0).de, contains('nicht auf Deutsch'));
  });

  test('near a limit it says so: the points are an estimate', () {
    String says(int points) => LetterWords.means(points.toDouble()).de;
    for (final points in [7, 8, 15, 16]) {
      expect(says(points), contains('Das ist knapp'), reason: '$points');
    }
    for (final points in [13, 14]) {
      expect(says(points), contains('Es fehlt nicht viel'), reason: '$points');
    }
    for (final points in [6, 9, 12, 17, 20]) {
      expect(says(points), isNot(matches(RegExp('knapp|fehlt'))));
    }
    // (Below A2 in writing no speaking helps: said before it happens, too.)
    expect([says(6), says(7)], everyElement(contains('kein B1')));
  });

  testWidgets('a letter of the list without a connection: said, and once', (
    tester,
  ) async {
    backend
      ..letters = [LettersBackend.brief('marked')]
      ..way = ['marked'];
    await show(tester, page());
    backend.reachable = false;
    await tap(tester, 'An Frau Berger');
    expect(find.text(LetterWords.notReached.de), findsOneWidget);
    // It doesn't come up later, over the letter being written.
    backend.reachable = true;
    await write(tester);
    await tester.pump(const Duration(seconds: 20));
    await settle(tester);
    expect(find.byType(TextField), findsOneWidget);
    await leave(tester);
  });

  testWidgets('trying it again without a connection says so', (tester) async {
    backend
      ..letters = [LettersBackend.brief('failed')]
      ..way = ['failed'];
    await show(tester, page());
    await tap(tester, 'An Frau Berger');
    expect(find.text(LetterWords.notMarked.de), findsOneWidget);
    backend.reachable = false;
    // (On a new phone it asks for the yes here, too.)
    await tap(tester, LetterWords.retry.de);
    await tap(tester, ChatWords.agree.de);
    expect(find.text(LetterWords.notReached.de), findsOneWidget);
    backend.reachable = true;
    await tap(tester, LetterWords.retry.de);
    expect(find.text(LetterWords.marking.de), findsOneWidget);
    await leave(tester);
  });

  testWidgets('put away: asked first, and it costs nothing', (tester) async {
    await show(tester, page());
    await begin(tester);
    await tap(tester, LetterWords.drop.de);
    expect(find.text(LetterWords.reallyDrop.de), findsOneWidget);
    await tap(tester, LetterWords.noDrop.de);
    expect(find.text(LetterWords.choose.de), findsOneWidget);
    await tap(tester, LetterWords.drop.de);
    await tap(tester, LetterWords.yesDrop.de);
    expect(find.text(LetterWords.begin.de), findsOneWidget);
    expect(backend.handedIn, isEmpty);
    await leave(tester);
  });

  testWidgets('more letters only where there is a shop', (tester) async {
    backend.left = 0;
    await show(tester, page());
    expect(find.text(LetterWords.more.de), findsNothing);
    await leave(tester);
    host.features = {'shop'};
    await show(tester, page());
    await tap(tester, LetterWords.more.de);
    expect(host.opened, ['shop']);
    await leave(tester);
  });

  testWidgets('it can\'t be read: said so, and tried again', (tester) async {
    backend.reachable = false;
    await show(tester, page());
    expect(find.text(LetterWords.notLoaded.de), findsOneWidget);
    backend.reachable = true;
    await tap(tester, LetterWords.retry.de);
    expect(find.text(LetterWords.begin.de), findsOneWidget);
    await leave(tester);
  });

  testWidgets('English under the German for a beginner', (tester) async {
    host.level = CefrLevel.a1;
    await show(tester, page());
    expect(onPage(tester), contains(LetterWords.what.en));
    await leave(tester);
  });

  testWidgets('a screen reader reads the points and the rule', (tester) async {
    final handle = tester.ensureSemantics();
    backend
      ..letters = [LettersBackend.brief('marked')]
      ..way = ['marked'];
    await show(tester, page());
    expect(
      find.bySemanticsLabel(RegExp(LetterWords.ruleSays.de)),
      findsOneWidget,
    );
    final mine = find.bySemanticsLabel(
      'An Frau Berger. Heute. 12 von 20 Punkten, ungefähr A2',
    );
    expect(
      tester
          .getSemantics(mine)
          .getSemanticsData()
          .hasAction(SemanticsAction.tap),
      isTrue,
    );
    await tap(tester, 'An Frau Berger');
    expect(
      find.bySemanticsLabel(RegExp('Korrektheit: 2 von 5')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('wann Sie wieder da sind: fehlt')),
      findsOneWidget,
    );
    await leave(tester);
    handle.dispose();
  });

  group('large text on a small phone', () {
    for (final (what, go) in <(String, Future<void> Function(WidgetTester))>[
      ('start', (t) async {}),
      ('question', (t) => tap(t, LetterWords.begin.de)),
      ('tasks', begin),
      ('writing', write),
      (
        'writing over the keyboard',
        (t) async {
          await write(t);
          t.view.viewInsets = const FakeViewPadding(bottom: 253 * 3);
          await settle(t);
          // A line of this text is 54 high, and there is room for more.
          final field = find.byType(TextField);
          expect(t.getSize(field).height, greaterThan(54 + 32));
          // It is still being written in, and in view.
          expect(t.widget<TextField>(field).focusNode!.hasFocus, isTrue);
          expect(field.hitTestable(), findsOneWidget);
        },
      ),
      (
        'handing in',
        (t) async {
          await write(t);
          await tap(t, LetterWords.handIn.de);
        },
      ),
    ]) {
      testWidgets(what, (tester) async {
        host.level = CefrLevel.a1;
        await show(tester, page(), size: const Size(320, 568), textScale: 2);
        await go(tester);
        expect(tester.takeException(), isNull);
        await leave(tester);
      });
    }

    testWidgets('a drag of the task puts the keyboard away', (tester) async {
      await show(tester, page(), size: const Size(375, 667), textScale: 2);
      await write(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 260 * 3);
      await settle(tester);
      final handIn = find.text(LetterWords.handIn.de);
      expect(handIn.hitTestable(), findsNothing);
      final focus = tester.widget<TextField>(find.byType(TextField)).focusNode!;
      expect(focus.hasFocus, isTrue);
      // (The task ends just above the sheet.)
      final sheet = tester.getRect(find.byType(TextField));
      await tester.dragFrom(
        sheet.topCenter - const Offset(0, 24),
        const Offset(0, -40),
      );
      await settle(tester);
      expect(focus.hasFocus, isFalse);
      tester.view.viewInsets = FakeViewPadding.zero;
      await settle(tester);
      expect(handIn.hitTestable(), findsOneWidget);
      await leave(tester);
    });

    testWidgets('result', (tester) async {
      host.level = CefrLevel.a1;
      backend
        ..letters = [LettersBackend.brief('marked')]
        ..way = ['marked'];
      await show(tester, page(), size: const Size(320, 568), textScale: 2);
      await tap(tester, 'An Frau Berger');
      expect(tester.takeException(), isNull);
      await leave(tester);
    });
  });

  testWidgets('its card: for whom an exam matters, and no page of the exam', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final (db, docs) = await phone();
      const place = LettersPlace();
      final mia = FakeHost(docs: docs, features: {'letters'});
      expect(place.menu(mia), isNull);
      await docs.write(LearnerRepository.meKey, {
        'goals': <String>['daily_life'],
      });
      expect(place.menu(mia), isNull);
      await docs.write(LearnerRepository.meKey, {
        'goals': <String>['exam'],
      });
      expect(place.menu(mia)?.title, 'Prüfungsbrief');
      await docs.write(LearnerRepository.meKey, {'exam': 'dtz'});
      expect(place.menu(mia)?.title, 'Prüfungsbrief');
      mia.features = {'letters', 'exam'};
      expect(place.menu(mia), isNull);
      await db.close();
    });
  });

  group('pictures', () {
    Future<void> picture(WidgetTester tester, String name, {Finder? at}) async {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
      await leave(tester);
    }

    const long = Size(390, 1240), longer = Size(390, 2150);

    testWidgets('the start', (tester) async {
      backend.letters = [LettersBackend.brief('marked')];
      await show(tester, page(), size: long);
      await picture(tester, 'letters_start_light');
    });

    testWidgets('the two tasks', (tester) async {
      await show(tester, page(), size: const Size(390, 1000));
      await begin(tester);
      await picture(tester, 'letters_tasks_light');
    });

    testWidgets('writing', (tester) async {
      await show(tester, page());
      await write(tester);
      time = now.add(const Duration(minutes: 12));
      await tester.pump(const Duration(seconds: 1));
      await picture(tester, 'letters_writing_light');
    });

    testWidgets('writing over the keyboard', (tester) async {
      await show(tester, page());
      await write(tester, 'Hallo Frau Berger,\n\nich kann nächste Woche');
      tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
      await settle(tester);
      await picture(tester, 'letters_keyboard_light');
    });

    testWidgets('on the phone, without a connection', (tester) async {
      host.level = CefrLevel.a1;
      await show(tester, page());
      await notSent(tester);
      await picture(tester, 'letters_waits_light');
    });

    testWidgets('the time is over', (tester) async {
      await show(tester, page());
      await write(tester);
      time = now.add(const Duration(minutes: 30));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await picture(tester, 'letters_over_light');
    });

    testWidgets('being marked', (tester) async {
      backend.way = ['marking'];
      await show(tester, page());
      await write(tester);
      await tap(tester, LetterWords.handIn.de);
      await tap(tester, LetterWords.handIn.de);
      await picture(tester, 'letters_marking_light');
    });

    for (final (name, brightness) in const [
      ('letters_result_light', Brightness.light),
      ('letters_result_dark', Brightness.dark),
    ]) {
      testWidgets(name, (tester) async {
        backend
          ..letters = [LettersBackend.brief('marked')]
          ..way = ['marked'];
        await show(tester, page(), size: longer, brightness: brightness);
        await tap(tester, 'An Frau Berger');
        await picture(tester, name);
      });
    }
  });
}
