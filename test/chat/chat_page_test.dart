import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/chat/chat_place.dart';
import 'package:german_tutor_mobile/course/allowance.dart';
import 'package:german_tutor_mobile/learner/learner_profile.dart';
import 'package:german_tutor_mobile/places/place.dart';

import '../places/fake_host.dart';
import 'chat_harness.dart';

/// "Schreiben" as the learner goes through it. (Without the phone's store:
/// the page has to do without one, too. What it keeps: chat_desk_test.)
void main() {
  late ChatBackend backend;
  late FakeHost host;
  var closed = 0;

  setUp(() {
    backend = ChatBackend();
    host = FakeHost(features: {'chat'}, api: backend.api(), now: now);
    closed = 0;
  });

  Widget page() => const ChatPlace().page(host, close: () => closed++);

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// The page, allowed.
  Future<void> open(WidgetTester tester, {double textScale = 1}) async {
    await show(tester, page(), textScale: textScale);
    await tap(tester, 'Einverstanden');
  }

  Future<void> write(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await settle(tester);
  }

  /// The page goes, and with it what still waits.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  }

  /// Everything the page says, also in marked text.
  Finder says(String text) => find.textContaining(text, findRichText: true);

  testWidgets('it asks once before anything is sent', (tester) async {
    await show(tester, page());
    expect(find.text('Na, was hast du heute vor?'), findsOneWidget);
    expect(find.text('Nico antwortet mit KI'), findsOneWidget);
    expect(find.textContaining('OpenAI (USA)'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
    await tap(tester, 'Nicht jetzt');
    expect(closed, 1);
    await tap(tester, 'Einverstanden');
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Nico antwortet mit KI'), findsNothing);
    expect(backend.messages, isEmpty);
    await leave(tester);
  });

  testWidgets('the answer appears as it is written, then the corrections', (
    tester,
  ) async {
    await open(tester);
    const text = 'Ich fahre mit der Bus.';
    await write(tester, text);
    expect(says(text), findsOneWidget);
    expect(find.text('schreibt …'), findsOneWidget);
    // The field is free again, the next message waits for this answer.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '',
    );
    backend.says('delta', {'text': 'Wohin'});
    await settle(tester);
    expect(find.text('Wohin'), findsOneWidget);
    backend.answers(text, 'Wohin fährst du denn?');
    await settle(tester);
    expect(find.text('Wohin fährst du denn?'), findsOneWidget);
    expect(find.text('Schreiben'), findsOneWidget);
    expect(find.text('dem Bus'), findsNothing);
    backend.says('marks', {
      'conversation': 'c1',
      'seq': 1,
      'marks': [busMark(text)],
    });
    await settle(tester);
    expect(find.text('dem Bus'), findsOneWidget);
    // Why: a tap away, and away again.
    expect(find.text('Dativ nach „mit“'), findsNothing);
    await tap(tester, 'dem Bus');
    expect(find.text('Dativ nach „mit“'), findsOneWidget);
    await tester.tap(find.text('dem Bus'));
    await settle(tester);
    expect(find.text('Dativ nach „mit“'), findsNothing);
    backend.ends();
    await leave(tester);
  });

  testWidgets('one that did not go can be sent again or changed', (
    tester,
  ) async {
    await open(tester);
    backend.reachable = false;
    await write(tester, 'Hallo Nico!');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(
      find.text('Noch nicht gesendet. Sprechi versucht es weiter.'),
      findsOneWidget,
    );
    await tap(tester, 'Ändern');
    expect(find.textContaining('gesendet'), findsNothing);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Hallo Nico!');
    backend.reachable = true;
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await settle(tester);
    backend
      ..says('error', {'again': true})
      ..ends();
    await settle(tester);
    expect(find.text('Es kam keine Antwort.'), findsOneWidget);
    await tap(tester, 'Nochmal senden');
    backend.answers('Hallo Nico!', 'Na!');
    await settle(tester);
    expect(find.text('Na!'), findsOneWidget);
    expect(find.text('Es kam keine Antwort.'), findsNothing);
    backend.ends();
    await leave(tester);
  });

  testWidgets('one written without a connection goes once the app is back', (
    tester,
  ) async {
    await open(tester);
    backend.reachable = false;
    await write(tester, 'Hallo Nico!');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(find.text('Nochmal senden'), findsOneWidget);
    // The learner turns the network on in the phone's settings.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    backend.reachable = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('Nochmal senden'), findsNothing);
    backend.answers('Hallo Nico!', 'Na!');
    await settle(tester);
    expect(find.text('Na!'), findsOneWidget);
    expect(backend.messages.map((m) => m.$1).toSet(), hasLength(1));
    backend.ends();
    await leave(tester);
  });

  testWidgets('an answer can be reported, his first line cannot', (
    tester,
  ) async {
    backend.page = {
      ...backend.page,
      'lines': [line(0, 'learner', 'Hallo!'), line(1, 'tutor', 'Der Auto!')],
    };
    await open(tester);
    expect(find.byTooltip('Antwort melden'), findsOneWidget);
    await tester.tap(find.byTooltip('Antwort melden'));
    await settle(tester);
    await tap(tester, 'Sie ist falsch');
    expect(find.text('Danke, die Antwort ist gemeldet.'), findsOneWidget);
    expect(backend.reports.single.$2, 'wrong');
    await leave(tester);
  });

  testWidgets('the day has an end, and says so calmly', (tester) async {
    backend.page = {...backend.page, 'left': 1};
    await open(tester);
    expect(find.text('Noch eine Nachricht heute'), findsOneWidget);
    await write(tester, 'Gute Nacht!');
    backend.answers('Gute Nacht!', 'Schlaf gut!', left: 0);
    await settle(tester);
    expect(find.textContaining('Morgen geht es weiter.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    backend.ends();
    await leave(tester);
  });

  testWidgets('what is too long is not cut and not sent', (tester) async {
    await open(tester);
    await write(tester, 'Hallo ' * 200);
    expect(find.text('Das ist zu lang für eine Nachricht.'), findsOneWidget);
    expect(backend.messages, isEmpty);
    await leave(tester);
  });

  testWidgets('days stand over their lines', (tester) async {
    backend.page = {
      ...backend.page,
      'lines': [
        line(0, 'learner', 'Hallo!', at: now.subtract(const Duration(days: 1))),
        line(1, 'tutor', 'Na!', at: now.subtract(const Duration(days: 1))),
      ],
    };
    await open(tester);
    double top(String text) => tester.getTopLeft(says(text)).dy;
    expect(top('Gestern') < top('Hallo!'), isTrue);
    expect(top('Na!') < top('Heute'), isTrue);
    expect(top('Heute') < top('Na, was hast du heute vor?'), isTrue);
    await leave(tester);
  });

  testWidgets('without the backend it says so, and can be asked again', (
    tester,
  ) async {
    backend.reachable = false;
    await show(tester, page());
    expect(
      find.text('Die Nachrichten lassen sich gerade nicht laden.'),
      findsOneWidget,
    );
    backend.reachable = true;
    await tap(tester, 'Nochmal versuchen');
    expect(find.text('Na, was hast du heute vor?'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('beginners read the page in English, too', (tester) async {
    host.level = CefrLevel.a1;
    await open(tester);
    expect(find.text('Writing'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    await leave(tester);
  });

  testWidgets('large letters on a small phone fit', (tester) async {
    await show(tester, page(), size: const Size(320, 568), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Einverstanden'));
    await settle(tester);
    await write(tester, 'Ich fahre mit der Bus nach Hause.');
    expect(tester.takeException(), isNull);
    await leave(tester);
  });

  group('pictures', () {
    Future<void> picture(WidgetTester tester, String name) async {
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/$name.png'),
      );
      await leave(tester);
    }

    const first = 'Heute ich fahre mit der Bus zu mein Bruder.';
    Map<String, dynamic> mark(String said, String correct, String label) => {
      ...busMark(first),
      'start': first.indexOf(said),
      'end': first.indexOf(said) + said.length,
      'said': said,
      'correct': correct,
      'key': label,
      'label_de': label,
    };

    final talk = [
      line(
        0,
        'tutor',
        'Na, wie war dein Tag?',
        at: now.subtract(const Duration(days: 1)),
      ),
      line(
        1,
        'learner',
        'Gut, danke! Ich habe lange gearbeitet.',
        at: now.subtract(const Duration(days: 1)),
      ),
      line(
        2,
        'tutor',
        'Oh, dann hast du dir den Feierabend verdient! Was machst du '
            'morgen?',
        at: now.subtract(const Duration(days: 1)),
      ),
      line(
        1,
        'learner',
        first,
        conversation: 'c2',
        marks: [
          mark('ich fahre', 'fahre ich', 'Das Verb steht an Position 2'),
          busMark(first),
          mark('mein Bruder', 'meinem Bruder', 'Dativ nach „zu“'),
        ],
      ),
      line(
        2,
        'tutor',
        'Wie schön! Wohnt dein Bruder weit weg?',
        conversation: 'c2',
      ),
    ];

    testWidgets('the question before the first message', (tester) async {
      await show(tester, page());
      await picture(tester, 'chat_question_light');
    });

    testWidgets('a conversation with its corrections', (tester) async {
      backend.page = {...backend.page, 'opening': null, 'lines': talk};
      await open(tester);
      await tap(tester, 'dem Bus');
      await picture(tester, 'chat_talk_light');
    });

    testWidgets('while he writes, in the dark, for beginners', (tester) async {
      host.level = CefrLevel.a1;
      backend.page = {
        ...backend.page,
        'opening': null,
        'lines': talk,
        'left': 4,
      };
      await show(tester, page(), brightness: Brightness.dark);
      await tap(tester, 'Einverstanden');
      await write(tester, 'Nein, er wohnt in die Nähe.');
      backend.says('delta', {'text': 'Dann seht ihr euch bestimmt oft! Und'});
      await settle(tester);
      await picture(tester, 'chat_writing_help_dark');
    });

    testWidgets('one that was not sent', (tester) async {
      await open(tester);
      backend.reachable = false;
      await write(tester, 'Ich gehe heute zum Arzt.');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      await picture(tester, 'chat_not_sent_light');
    });
  });

  group('the card, Heute and the settings', () {
    test('a learner with a level has the card', () {
      expect(const ChatPlace().menu(host)!.title, 'Schreiben');
      host.level = null;
      expect(const ChatPlace().menu(host), isNull);
    });

    test('Heute says it once the minutes are used up, and only then', () {
      LiveAllowance minutes(int left) => LiveAllowance(
        limited: true,
        period: MinutesPeriod.week,
        totalSeconds: 600,
        leftSeconds: left,
        minCallSeconds: 60,
        missionSeconds: 180,
        freeSeconds: 300,
        startsAt: now.subtract(const Duration(days: 3)),
        renewsAt: now.add(const Duration(days: 4)),
        todaySeconds: 0,
        today: '2026-12-24',
      );
      expect(const ChatPlace().today(host), isNull);
      host.allowance = minutes(400);
      expect(const ChatPlace().today(host), isNull);
      host.allowance = minutes(10);
      final offer = const ChatPlace().today(host)!;
      expect(
        (offer.line.de, offer.turn),
        ('Schreiben geht weiter.', TodayTurn.last),
      );
    });

    testWidgets('the yes can be said and taken back', (tester) async {
      final rows = FakeRows();
      late StateSetter again;
      await show(
        tester,
        SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) {
              again = setState;
              return const ChatPlace().settings(host, rows)!;
            },
          ),
        ),
      );
      expect(find.text('Noch nicht gefragt'), findsOneWidget);
      again(() => rows.opened = 'writing');
      await settle(tester);
      await tap(tester, 'Nicht erlaubt');
      await settle(tester);
      final patch = backend.requests.singleWhere((r) => r.method == 'PATCH');
      expect(patch.url.path, '/v1/me');
    });
  });
}
