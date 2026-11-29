// TEMPORARY (smile release check, 2026-11-29): the real sign-in screen and
// tutor screen, wired like AuthGate, with a sign-in that always succeeds and
// presses the first sign-in button by itself once it's enabled. Delete when
// the check is done.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:rive/rive.dart';

import 'config/env.dart';
import 'screens/live_tutor_screen.dart';
import 'screens/sign_in_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/ambient_backdrop.dart';
import 'widgets/page_switch.dart';
import 'widgets/sign_in_button.dart';
import 'widgets/tutor_presence.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RiveNative.init();
  await Env.load();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _Gate(),
    ),
  );
}

class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  final _nico = TutorPresence();
  bool _signedIn = false;
  bool _handOver = false;
  Timer? _press;

  @override
  void initState() {
    super.initState();
    // Sign in 7 s after opening, once the buttons are up and the greeting is over.
    _press = Timer(const Duration(milliseconds: 7000), _pressSignIn);
  }

  void _pressSignIn() {
    void visit(Element element) {
      final widget = element.widget;
      if (widget is SignInButton && widget.onPressed != null) {
        widget.onPressed!();
        throw _Pressed();
      }
      element.visitChildren(visit);
    }

    try {
      context.visitChildElements(visit);
    } on _Pressed {
      return;
    }
    _press = Timer(const Duration(milliseconds: 300), _pressSignIn);
  }

  @override
  void dispose() {
    _press?.cancel();
    _nico.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AmbientWash(
    child: PageSwitch(
      handOver: _handOver,
      child: _signedIn
          ? LiveTutorScreen(key: const ValueKey('tutor'), presence: _nico)
          : SignInScreen(
              key: const ValueKey('sign-in'),
              presence: _nico,
              onSignIn: (_) async {
                await Future<void>.delayed(const Duration(milliseconds: 600));
                return true;
              },
              onWelcomed: () {
                setState(() {
                  _signedIn = true;
                  _handOver = true;
                });
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _handOver = false,
                );
              },
            ),
    ),
  );
}

class _Pressed implements Exception {}
