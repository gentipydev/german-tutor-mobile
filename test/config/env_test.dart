import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/config/env.dart';

void main() {
  final complete = {for (final key in Env.required) key: 'x'};

  group('missingKeys', () {
    test('a complete .env misses nothing', () {
      expect(Env.missingKeys(complete), isEmpty);
    });

    test('absent and empty keys are both missing', () {
      final env = {...complete, 'GOOGLE_IOS_CLIENT_ID': '  '}
        ..remove('SUPABASE_URL');
      expect(Env.missingKeys(env), ['SUPABASE_URL', 'GOOGLE_IOS_CLIENT_ID']);
    });
  });

  group('values', () {
    tearDown(dotenv.clean);

    test('optional switches fall back to their defaults', () {
      dotenv.loadFromString(envString: 'BACKEND_URL=ws://localhost:8000');
      expect(Env.backendUrl, 'ws://localhost:8000');
      expect(Env.echoGuard, isTrue);
      expect(Env.echoCancel, isFalse);
      expect(Env.liveTimingLog, isFalse);
      expect(Env.reduceMotion, isFalse);
      expect(Env.tourSeconds, 3);
      expect(Env.tourStart, '');
      expect(Env.alwaysSignIn, isFalse);
    });

    test('values in .env win over the defaults', () {
      dotenv.loadFromString(
        envString: [
          'ECHO_GUARD=false',
          'ECHO_CANCEL=true',
          'LIVE_TIMING_LOG=true',
          '# a comment',
          'TOUR_SECONDS=10',
          'TOUR_START=loudness',
          'SIGN_IN_ALWAYS=true',
        ].join('\n'),
      );
      expect(Env.echoGuard, isFalse);
      expect(Env.echoCancel, isTrue);
      expect(Env.liveTimingLog, isTrue);
      expect(Env.tourSeconds, 10);
      expect(Env.tourStart, 'loudness');
      expect(Env.alwaysSignIn, isTrue);
    });
  });

  test('NOTEBOOK_DEMO picks a demo level, or none', () {
    for (final off in ['', 'false', ' FALSE ', '0', 'no']) {
      expect(Env.demoFor(off), isNull, reason: off);
    }
    expect(Env.demoFor('true'), 'B1');
    expect(Env.demoFor('a1'), 'A1');
    expect(Env.demoFor('Empty'), 'EMPTY');
  });

  test('the backend\'s HTTP URL is its WebSocket one, ws → http', () {
    expect(
      Env.httpUrlFor('ws://localhost:8000').toString(),
      'http://localhost:8000',
    );
    expect(
      Env.httpUrlFor('wss://api.example.com/tutor').toString(),
      'https://api.example.com/tutor',
    );
    expect(
      Env.httpUrlFor('http://10.0.2.2:8000').toString(),
      'http://10.0.2.2:8000',
    );
  });
}
