import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/backend/backend_wake.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Uri> sent;
  late DateTime clock;

  BackendWake wake({
    String baseUrl = 'https://german-tutor-backend.onrender.com',
    Future<http.Response> Function(http.Request)? answer,
  }) => BackendWake(
    client: MockClient((request) async {
      sent.add(request.url);
      return answer == null
          ? http.Response('{"status":"ok"}', 200)
          : answer(request);
    }),
    baseUrl: baseUrl,
    now: () => clock,
  );

  setUp(() {
    sent = [];
    clock = DateTime(2026, 12, 16, 10);
  });

  test('the ping goes to /health over HTTP', () {
    expect(
      wake(baseUrl: 'https://german-tutor-backend.onrender.com/').healthUrl,
      Uri.parse('https://german-tutor-backend.onrender.com/health'),
    );
    expect(
      wake(baseUrl: 'http://localhost:8000').healthUrl,
      Uri.parse('http://localhost:8000/health'),
    );
  });

  test('start pings once, at once', () async {
    final w = wake();
    w.start();
    await pumpEventQueue();
    expect(sent, [
      Uri.parse('https://german-tutor-backend.onrender.com/health'),
    ]);
    w.stop();
  });

  test('coming back after a while pings again', () async {
    final w = wake();
    await w.ping();
    clock = clock.add(const Duration(minutes: 20));
    w.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(sent, hasLength(2));
  });

  test('a short trip away (the sign-in sheet) sends no second ping', () async {
    final w = wake();
    await w.ping();
    clock = clock.add(const Duration(seconds: 30));
    w.didChangeAppLifecycleState(AppLifecycleState.inactive);
    w.didChangeAppLifecycleState(AppLifecycleState.paused);
    w.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect(sent, hasLength(1));
  });

  test('leaving the app sends nothing', () async {
    final w = wake();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.detached,
    ]) {
      w.didChangeAppLifecycleState(state);
    }
    await pumpEventQueue();
    expect(sent, isEmpty);
  });

  test('no second ping while one waits for a waking backend', () async {
    final waking = Completer<http.Response>();
    final w = wake(answer: (_) => waking.future);
    unawaited(w.ping());
    await pumpEventQueue();
    clock = clock.add(const Duration(minutes: 20));
    w.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await w.ping();
    expect(sent, hasLength(1));
    waking.complete(http.Response('{"status":"ok"}', 200));
    await pumpEventQueue();
    await w.ping();
    expect(sent, hasLength(2));
  });

  test('an unreachable or failing backend never throws', () async {
    final down = wake(answer: (_) => throw const SocketLikeException());
    await expectLater(down.ping(), completes);

    final error = wake(answer: (_) async => http.Response('', 503));
    await expectLater(error.ping(), completes);

    var asked = 0;
    final slow = BackendWake(
      client: MockClient((_) {
        asked++;
        return Completer<http.Response>().future;
      }),
      baseUrl: 'http://localhost:8000',
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(slow.ping(), completes);
    // The timed-out ping no longer blocks the next one.
    await slow.ping();
    expect(asked, 2);
  });
}

class SocketLikeException implements Exception {
  const SocketLikeException();
}
