import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/theme/app_theme.dart';
import 'package:german_tutor_mobile/auth/sign_in_provider.dart';
import 'package:german_tutor_mobile/widgets/sign_in_button.dart';

Widget _host(Widget button) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(body: Center(child: button)),
);

Finder _logoOf(SignInProvider provider) => switch (provider) {
  SignInProvider.google => find.byType(GoogleLogo),
  SignInProvider.facebook => find.byType(FacebookLogo),
};

void main() {
  for (final provider in SignInProvider.values) {
    testWidgets('${provider.name}: its logo alone on a round button', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(SignInButton(provider: provider, onPressed: () {})),
      );
      expect(
        tester.getSize(find.byType(SignInButton)),
        const Size.square(SignInButton.size),
      );
      expect(tester.getRect(_logoOf(provider)).size, const Size.square(28));
      expect(
        tester.getCenter(_logoOf(provider)),
        tester.getCenter(find.byType(SignInButton)),
      );
      expect(find.byType(Text), findsNothing);
    });
  }

  testWidgets('it signs in on a tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        SignInButton(provider: SignInProvider.google, onPressed: () => taps++),
      ),
    );
    await tester.tap(find.byType(SignInButton));
    expect(taps, 1);
  });

  testWidgets('busy: a ring goes around it, taking no room; taps are ignored', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        SignInButton(
          provider: SignInProvider.google,
          onPressed: () => taps++,
          busy: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    final button = tester.getRect(find.byType(SignInButton));
    expect(button.size, const Size.square(SignInButton.size));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    expect(ring.center, button.center);
    expect(ring.width, greaterThan(button.width));
    await tester.tap(find.byType(SignInButton));
    expect(taps, 0);
  });

  testWidgets('screen readers hear the whole "Continue with …"', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final provider in SignInProvider.values) {
      await tester.pumpWidget(
        _host(SignInButton(provider: provider, onPressed: () {})),
      );
      expect(
        find.bySemanticsLabel(SignInButton.labelFor(provider)),
        findsOneWidget,
      );
    }
    semantics.dispose();
  });

  testWidgets('without onPressed it dims and reads as disabled', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        const SignInButton(provider: SignInProvider.google, onPressed: null),
      ),
    );
    await tester.pumpAndSettle();
    final fade = tester.widget<AnimatedOpacity>(
      find
          .descendant(
            of: find.byType(SignInButton),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    );
    expect(fade.opacity, lessThan(1));
    expect(
      tester.getSemantics(find.byType(SignInButton)),
      isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
    );
    semantics.dispose();
  });
}
