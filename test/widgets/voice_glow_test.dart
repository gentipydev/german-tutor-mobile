import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/widgets/tutor_lip_sync.dart';
import 'package:german_tutor_mobile/widgets/voice_glow.dart';

/// A page that keeps a [VoiceGlowFollower], as the pages that show Nico do.
class _Page extends StatefulWidget {
  const _Page({required this.lipSync, required this.glow});

  final TutorLipSync lipSync;
  final ValueNotifier<double> glow;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with SingleTickerProviderStateMixin {
  late final _follower = VoiceGlowFollower(
    vsync: this,
    lipSync: widget.lipSync,
    into: widget.glow,
  );

  @override
  void initState() {
    super.initState();
    _follower;
  }

  @override
  void dispose() {
    _follower.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('his light swells with his voice, quickly, and fades slowly '
      'once he stops; a quiet page draws no frames for it', (tester) async {
    final lipSync = TutorLipSync();
    final glow = ValueNotifier(0.0);
    addTearDown(lipSync.dispose);
    addTearDown(glow.dispose);
    await tester.pumpWidget(_Page(lipSync: lipSync, glow: glow));
    expect(tester.binding.hasScheduledFrame, isFalse);

    lipSync.level = 0.8;
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final up = glow.value;
    expect(up, greaterThan(0.3), reason: 'quick to swell');
    expect(up, lessThan(0.8), reason: 'eased, not at once');

    lipSync.stop();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(glow.value, greaterThan(up * 0.6), reason: 'slow to fade');
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(glow.value, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('a glow the page before left fading fades on here', (
    tester,
  ) async {
    final lipSync = TutorLipSync();
    final glow = ValueNotifier(0.4);
    addTearDown(lipSync.dispose);
    addTearDown(glow.dispose);
    await tester.pumpWidget(_Page(lipSync: lipSync, glow: glow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(glow.value, inExclusiveRange(0.0, 0.4));
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(glow.value, 0);
  });
}
