import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/widgets/app_toast.dart';

const _title = 'Hoppla!';
const _message = "Sign-in didn't work. Please try again.";

final _toast = find.text(_title);

/// Opens an empty screen that counts the taps reaching it, and returns a
/// context to show toasts from.
Future<BuildContext> _open(
  WidgetTester tester, {
  bool reduceMotion = false,
  VoidCallback? onScreenTap,
}) async {
  late BuildContext screen;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
      home: Builder(
        builder: (context) {
          screen = context;
          return Scaffold(
            body: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onScreenTap,
              child: const SizedBox.expand(),
            ),
          );
        },
      ),
    ),
  );
  return screen;
}

Future<ToastHandle> _show(
  WidgetTester tester,
  BuildContext context, {
  String title = _title,
}) async {
  final handle = showToast(
    context,
    title: title,
    message: _message,
    tone: ToastTone.error,
  );
  await tester.pump();
  return handle;
}

/// Plays a toast's entrance or exit through: one frame to start it, one to
/// finish it.
Future<void> _play(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('drops in from above, stays its time, then slides away', (
    tester,
  ) async {
    final context = await _open(tester);
    await _show(tester, context);
    expect(find.text(_message), findsOneWidget);
    expect(tester.getRect(_toast).bottom, lessThan(0));

    await _play(tester);
    expect(tester.getRect(_toast).top, greaterThan(0));

    await tester.pump(const Duration(seconds: 3)); // 3.6 s
    expect(_toast, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500)); // 4.1 s: leaving
    await _play(tester);
    expect(_toast, findsNothing);
  });

  testWidgets('a tap sends it away sooner', (tester) async {
    final context = await _open(tester);
    await _show(tester, context);
    await _play(tester);
    await tester.tap(_toast);
    await _play(tester);
    expect(_toast, findsNothing);
  });

  testWidgets('a swipe up sends it away; a short one springs back', (
    tester,
  ) async {
    final context = await _open(tester);
    await _show(tester, context);
    await _play(tester);
    final rest = tester.getRect(_toast).top;

    // Just past the drag slop, slowly: not enough.
    await tester.timedDrag(
      _toast,
      const Offset(0, -22),
      const Duration(milliseconds: 400),
    );
    await _play(tester);
    expect(tester.getRect(_toast).top, moreOrLessEquals(rest, epsilon: 0.5));

    // Far enough.
    await tester.timedDrag(
      _toast,
      const Offset(0, -80),
      const Duration(milliseconds: 600),
    );
    await _play(tester);
    expect(_toast, findsNothing);
  });

  testWidgets('a quick flick up sends it away', (tester) async {
    final context = await _open(tester);
    await _show(tester, context);
    await _play(tester);
    // 30 px up in 16 ms: short of the swipe distance once the drag slop is
    // taken, so only the speed sends it.
    final gesture = await tester.startGesture(tester.getCenter(_toast));
    for (var i = 1; i <= 4; i++) {
      await gesture.moveBy(
        const Offset(0, -7.5),
        timeStamp: Duration(milliseconds: 4 * i),
      );
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 18));
    await _play(tester);
    expect(_toast, findsNothing);
  });

  testWidgets('pulled down it only gives a little, then settles back', (
    tester,
  ) async {
    final context = await _open(tester);
    await _show(tester, context);
    await _play(tester);
    final rest = tester.getRect(_toast).top;

    final gesture = await tester.startGesture(tester.getCenter(_toast));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 15));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getRect(_toast).top - rest, inInclusiveRange(1, 10));
    await gesture.up();
    await _play(tester);
    expect(tester.getRect(_toast).top, moreOrLessEquals(rest, epsilon: 0.5));
    expect(_toast, findsOneWidget);
  });

  testWidgets('a new toast replaces the one showing', (tester) async {
    final context = await _open(tester);
    await _show(tester, context, title: 'First');
    await _play(tester);
    await _show(tester, context, title: 'Second');
    await _play(tester);
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
  });

  testWidgets('dismiss() sends it away, and once it has gone does nothing', (
    tester,
  ) async {
    final context = await _open(tester);
    final handle = await _show(tester, context);
    await _play(tester);
    handle.dismiss();
    await _play(tester);
    expect(_toast, findsNothing);
    handle.dismiss();
    await tester.pump();
  });

  testWidgets('touches beside the toast reach the screen below', (
    tester,
  ) async {
    var taps = 0;
    final context = await _open(tester, onScreenTap: () => taps++);
    await _show(tester, context);
    await _play(tester);
    await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
    expect(taps, 1);
    expect(_toast, findsOneWidget);
  });

  testWidgets('with reduce motion it arrives and leaves at once', (
    tester,
  ) async {
    final context = await _open(tester, reduceMotion: true);
    await _show(tester, context);
    expect(tester.getRect(_toast).top, greaterThan(0));
    await tester.tap(_toast);
    await tester.pump();
    expect(_toast, findsNothing);
  });
}
