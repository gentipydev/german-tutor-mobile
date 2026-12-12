import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/live/mic_access.dart';

const _mic = MethodChannel('deutsch_mit_nico/mic');
const _recorder = MethodChannel('com.llfbandit.record/messages');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <String>[];

  setUp(calls.clear);
  tearDown(() {
    messenger.setMockMethodCallHandler(_mic, null);
    messenger.setMockMethodCallHandler(_recorder, null);
  });

  void answer(Object? Function(MethodCall call) reply) =>
      messenger.setMockMethodCallHandler(_mic, (call) async {
        calls.add(call.method);
        return reply(call);
      });

  void recorder({required bool allows}) =>
      messenger.setMockMethodCallHandler(_recorder, (call) async {
        calls.add('recorder.${call.method}');
        return call.method == 'hasPermission' ? allows : null;
      });

  test('reads the permission without asking', () async {
    final access = PlatformMicAccess();
    for (final (said, known) in [
      ('granted', MicPermission.granted),
      ('denied', MicPermission.denied),
      ('undetermined', MicPermission.undetermined),
      ('unknown', MicPermission.unknown),
      ('anything', MicPermission.unknown),
    ]) {
      answer((_) => said);
      expect(await access.status(), known);
    }
    expect(calls.toSet(), {'status'});
  });

  test('no channel (tests, other platforms) reads as unknown', () async {
    expect(await PlatformMicAccess().status(), MicPermission.unknown);
    expect(await PlatformMicAccess().openSettings(), isFalse);
  });

  test('asks through the recorder, and remembers a no for the run', () async {
    final access = PlatformMicAccess();
    recorder(allows: false);
    expect(await access.request(), isFalse);
    expect(access.deniedThisRun, isTrue);
    expect(calls, contains('recorder.hasPermission'));
    expect(calls.last, 'recorder.dispose');

    recorder(allows: true);
    expect(await access.request(), isTrue);
    expect(access.deniedThisRun, isFalse);
  });

  test('a mic allowed in Settings clears the no', () async {
    final access = PlatformMicAccess();
    recorder(allows: false);
    await access.request();
    answer((_) => 'granted');
    expect(await access.status(), MicPermission.granted);
    expect(access.deniedThisRun, isFalse);
  });

  test('opens the app\'s Settings page', () async {
    answer((call) => call.method == 'openSettings');
    expect(await PlatformMicAccess().openSettings(), isTrue);
    expect(calls, ['openSettings']);
  });
}
