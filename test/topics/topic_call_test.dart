import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/course/sprechzeit.dart';
import 'package:german_tutor_mobile/live/call_request.dart';
import 'package:german_tutor_mobile/live/expression_director.dart';
import 'package:german_tutor_mobile/live/gpt_live_client.dart';
import 'package:german_tutor_mobile/live/live_tutor_session.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/screens/live_tutor_screen.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/topics/topic_models.dart';
import 'package:german_tutor_mobile/widgets/ambient_backdrop.dart';
import 'package:german_tutor_mobile/widgets/tutor_presence.dart';

import '../screens/cheat_sheet_harness.dart';
import 'fake_topics.dart';

/// "Diskutier es live mit {tutor}": the tutor page starts the usual
/// conversation by itself, with the topic in its address (the backend adds
/// one line about it). Never a real call here: the conversation is a
/// stand-in that records its starts.
class _Talk extends LiveTutorSession {
  _Talk(TutorLipSync lipSync, ExpressionDirector director)
    : super(
        lipSync: lipSync,
        director: director,
        accessToken: () async => null,
      );

  final startedWith = <String?>[];

  @override
  Future<void> start() async => startedWith.add(request?.topic);
}

class _Access implements MicAccess {
  _Access(this.now);

  MicPermission now;

  @override
  bool deniedThisRun = false;

  @override
  Future<MicPermission> status() async => now;

  @override
  Future<bool> request() async => true;

  @override
  Future<bool> openSettings() async => true;
}

void main() {
  test('the topic rides in the address, beside the tutor', () {
    final uri = GptLiveClient(
      uri: Uri.parse('wss://example.test/v1/live'),
      token: 't',
      tutor: 'emma',
      topic: 'homeoffice',
    ).uri;
    expect(uri.queryParameters, {'tutor': 'emma', 'topic': 'homeoffice'});
    expect(
      GptLiveClient(
        uri: Uri.parse('wss://example.test/v1/live'),
        token: 't',
      ).uri.query,
      isEmpty,
    );
  });

  Future<({List<_Talk> talks, List<int> taken, List<int> micPages})> open(
    WidgetTester tester, {
    required MicPermission mic,
    String? topic = 'homeoffice',
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final talks = <_Talk>[];
    final taken = <int>[];
    final micPages = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: AmbientWash(
          child: LiveTutorScreen(
            presence: TutorPresence(),
            micAccess: _Access(mic),
            startOnOpen: true,
            request: topic == null ? null : CallRequest(topic: topic),
            onRequestTaken: () => taken.add(1),
            onMicNeeded: () {
              micPages.add(1);
              return true;
            },
            session: (lipSync, director) {
              final talk = _Talk(lipSync, director);
              talks.add(talk);
              return talk;
            },
          ),
        ),
      ),
    );
    for (var t = 0; t < 4000; t += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (talks: talks, taken: taken, micPages: micPages);
  }

  testWidgets('with the mic allowed: the conversation starts by itself, '
      'about the topic, which is then used', (tester) async {
    final run = await open(tester, mic: MicPermission.granted);
    expect(run.talks.single.startedWith, ['homeoffice']);
    expect(run.taken, [1]);
    expect(run.micPages, isEmpty);
  });

  testWidgets('without the mic: the mic page first; the topic waits', (
    tester,
  ) async {
    final run = await open(tester, mic: MicPermission.denied);
    expect(run.talks.single.startedWith, isEmpty);
    expect(run.micPages, [1]);
    expect(run.taken, isEmpty);
  });

  testWidgets('a conversation of a feature\'s own: what it is stands under the '
      'tutor until it starts, once', (tester) async {
    var taken = 0;
    final page = await openTutorPage(
      tester,
      request: const CallRequest(
        play: 'appointments',
        item: '7',
        title: (de: 'Termin: Bürgeramt', en: 'Appointment: citizens\' office'),
      ),
      onTopicTaken: () => taken++,
    );
    expect(find.text('Termin: Bürgeramt'), findsOneWidget);
    expect(find.text('Appointment: citizens\' office'), findsOneWidget);
    await tapOrb(tester);
    expect(page.session.requests.single?.item, '7');
    expect(page.session.topics, [null]);
    expect(taken, 1);
    expect(find.text('Termin: Bürgeramt'), findsNothing);
  });

  testWidgets('a free conversation asked for is never the offered Sprechzeit', (
    tester,
  ) async {
    final page = await openTutorPage(
      tester,
      request: const CallRequest(),
      startOnOpen: true,
      offer: SprechzeitOffer(
        topic: TopicList.fromJson(listJson()).topics
            .firstWhere((t) => t.id == 'baecker'),
        minutes: 4,
      ),
    );
    await frames(tester, 1500);
    expect(page.session.topics, [null]);
    expect(page.session.missions, [false]);
  });
}
