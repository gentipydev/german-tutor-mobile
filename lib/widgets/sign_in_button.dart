import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../auth/sign_in_provider.dart';
import '../theme/app_tokens.dart';
import '../theme/theme_context.dart';

/// A round sign-in button: the provider's logo alone on soft glass, a
/// translucent white fill that lets the backdrop show through, with a
/// hairline edge and no shadow. Google and Facebook both allow their logo
/// alone on a round button. Screen readers hear the whole "Continue with
/// Google".
///
/// A tap gives a light tap under the finger (2026-12-12).
///
/// While [busy] a thin ring spins around it (outside its layout box, so it
/// takes no room) and taps are ignored. Without [onPressed] (another sign-in
/// is running) it dims.
class SignInButton extends StatelessWidget {
  const SignInButton({
    super.key,
    required this.provider,
    required this.onPressed,
    this.busy = false,
  });

  static String labelFor(SignInProvider provider) => switch (provider) {
    SignInProvider.google => 'Continue with Google',
    SignInProvider.facebook => 'Continue with Facebook',
  };

  /// Its diameter.
  static const size = 60.0;

  /// The gap between the button and the busy ring around it.
  static const _ring = 6.0;
  static const _logo = 28.0;

  /// The glass: how much white the fill holds, and how strong the hairline
  /// edge is (in the theme's ink, so it's warm in light, pale in dark).
  static const _fillLight = 0.6;
  static const _fillDark = 0.07;
  static const _edgeLight = 0.12;
  static const _edgeDark = 0.14;
  static const _edgeWidth = 0.5;

  final SignInProvider provider;
  final VoidCallback? onPressed;
  final bool busy;

  String get label => labelFor(provider);

  @override
  Widget build(BuildContext context) {
    final dark = context.theme.brightness == Brightness.dark;
    final disabled = onPressed == null && !busy;
    return Semantics(
      button: true,
      enabled: !busy && !disabled,
      label: label,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (busy)
              _BusyRing(size: size + _ring * 2, color: context.colors.primary),
            AnimatedOpacity(
              opacity: disabled ? 0.45 : 1,
              duration: context.motion(AppMotion.standard),
              // No shadow: it would show through the translucent fill as a
              // smudge.
              child: Material(
                color: Colors.white.withValues(
                  alpha: dark ? _fillDark : _fillLight,
                ),
                shape: CircleBorder(
                  side: BorderSide(
                    width: _edgeWidth,
                    color: context.colors.onSurface.withValues(
                      alpha: dark ? _edgeDark : _edgeLight,
                    ),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: busy || onPressed == null
                      ? null
                      : () {
                          HapticFeedback.lightImpact();
                          onPressed!();
                        },
                  child: Center(
                    child: AnimatedOpacity(
                      opacity: busy ? 0.4 : 1,
                      duration: context.motion(AppMotion.quick),
                      child: switch (provider) {
                        SignInProvider.google => const GoogleLogo(size: _logo),
                        SignInProvider.facebook => const FacebookLogo(
                          size: _logo,
                        ),
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The spinner around the button while it signs in, fading in. It is bigger
/// than the button's layout box and paints outside it, so the button keeps
/// no room for it.
class _BusyRing extends StatelessWidget {
  const _BusyRing({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: context.motion(AppMotion.standard),
      builder: (context, t, ring) => Opacity(opacity: t, child: ring),
      child: OverflowBox(
        maxWidth: size,
        maxHeight: size,
        child: SizedBox.square(
          dimension: size,
          child: CircularProgressIndicator(strokeWidth: 2, color: color),
        ),
      ),
    );
  }
}

/// Google's four-colour "G", drawn from the official 48×48 logo paths.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _GoogleLogoPainter());
}

class _GoogleLogoPainter extends CustomPainter {
  const _GoogleLogoPainter();

  static final _parts = <(Color, Path)>[
    (
      const Color(0xFFEA4335),
      Path()
        ..moveTo(24, 9.5)
        ..cubicTo(27.54, 9.5, 30.71, 10.72, 33.21, 13.1)
        ..lineTo(40.06, 6.25)
        ..cubicTo(35.9, 2.38, 30.47, 0, 24, 0)
        ..cubicTo(14.62, 0, 6.51, 5.38, 2.56, 13.22)
        ..lineTo(10.54, 19.41)
        ..cubicTo(12.43, 13.72, 17.74, 9.5, 24, 9.5)
        ..close(),
    ),
    (
      const Color(0xFF4285F4),
      Path()
        ..moveTo(46.98, 24.55)
        ..cubicTo(46.98, 22.98, 46.83, 21.46, 46.6, 20)
        ..lineTo(24, 20)
        ..lineTo(24, 29.02)
        ..lineTo(36.94, 29.02)
        ..cubicTo(36.36, 31.98, 34.68, 34.5, 32.16, 36.2)
        ..lineTo(39.89, 42.2)
        ..cubicTo(44.4, 38.02, 46.98, 31.84, 46.98, 24.55)
        ..close(),
    ),
    (
      const Color(0xFFFBBC05),
      Path()
        ..moveTo(10.53, 28.59)
        ..cubicTo(10.05, 27.14, 9.77, 25.6, 9.77, 24)
        ..cubicTo(9.77, 22.4, 10.04, 20.86, 10.53, 19.41)
        ..lineTo(2.55, 13.22)
        ..cubicTo(0.92, 16.46, 0, 20.12, 0, 24)
        ..cubicTo(0, 27.88, 0.92, 31.54, 2.56, 34.78)
        ..lineTo(10.53, 28.59)
        ..close(),
    ),
    (
      const Color(0xFF34A853),
      Path()
        ..moveTo(24, 48)
        ..cubicTo(30.48, 48, 35.93, 45.87, 39.89, 42.19)
        ..lineTo(32.16, 36.19)
        ..cubicTo(30.01, 37.64, 27.24, 38.49, 24, 38.49)
        ..cubicTo(17.74, 38.49, 12.43, 34.27, 10.53, 28.58)
        ..lineTo(2.55, 34.77)
        ..cubicTo(6.51, 42.62, 14.62, 48, 24, 48)
        ..close(),
    ),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 48, size.height / 48);
    final paint = Paint()..isAntiAlias = true;
    for (final (color, path) in _parts) {
      canvas.drawPath(path, paint..color = color);
    }
  }

  @override
  bool shouldRepaint(_GoogleLogoPainter oldDelegate) => false;
}

/// Facebook's round logo: the white "f" in the blue circle, drawn from the
/// official 24×24 mark (via Simple Icons). The "f" is a hole in the circle,
/// so a white disc sits behind it to keep it white on the dark fill too.
class FacebookLogo extends StatelessWidget {
  const FacebookLogo({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: const _FacebookLogoPainter(),
  );
}

class _FacebookLogoPainter extends CustomPainter {
  const _FacebookLogoPainter();

  static const _blue = Color(0xFF0866FF);

  static final _mark = Path()
    ..moveTo(9.101, 23.691)
    ..lineTo(9.101, 15.711)
    ..lineTo(6.627, 15.711)
    ..lineTo(6.627, 12.044)
    ..lineTo(9.101, 12.044)
    ..lineTo(9.101, 10.464)
    ..cubicTo(9.101, 6.379, 10.949, 4.486, 14.959, 4.486)
    ..cubicTo(15.36, 4.486, 15.914, 4.528, 16.427, 4.589)
    ..arcToPoint(
      const Offset(17.568, 4.784),
      radius: const Radius.circular(8.68),
    )
    ..lineTo(17.568, 8.109)
    ..arcToPoint(
      const Offset(16.915, 8.073),
      radius: const Radius.circular(8.623),
      clockwise: false,
    )
    ..arcToPoint(
      const Offset(16.182, 8.064),
      radius: const Radius.circular(26.805),
      clockwise: false,
    )
    ..cubicTo(15.475, 8.064, 14.923, 8.16, 14.507, 8.373)
    ..arcToPoint(
      const Offset(13.828, 8.995),
      radius: const Radius.circular(1.686),
      clockwise: false,
    )
    ..cubicTo(13.57, 9.415, 13.454, 9.99, 13.454, 10.747)
    ..lineTo(13.454, 12.044)
    ..lineTo(17.373, 12.044)
    ..lineTo(16.987, 14.147)
    ..lineTo(16.7, 15.711)
    ..lineTo(13.454, 15.711)
    ..lineTo(13.454, 23.956)
    ..cubicTo(19.396, 23.238, 24, 18.179, 24, 12.044)
    ..cubicTo(24, 5.417, 18.627, 0.044, 12, 0.044)
    ..cubicTo(5.373, 0.044, 0, 5.417, 0, 12.044)
    ..cubicTo(0, 17.672, 3.874, 22.394, 9.101, 23.691)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()..isAntiAlias = true;
    // Just inside the circle, so no white fringe shows around it.
    canvas.drawCircle(
      const Offset(12, 12.044),
      11.75,
      paint..color = Colors.white,
    );
    canvas.drawPath(_mark, paint..color = _blue);
  }

  @override
  bool shouldRepaint(_FacebookLogoPainter oldDelegate) => false;
}
