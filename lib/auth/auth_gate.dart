import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/live_tutor_screen.dart';
import '../screens/sign_in_screen.dart';
import '../widgets/ambient_backdrop.dart';
import '../widgets/page_switch.dart';
import '../widgets/tutor_presence.dart';
import 'auth_service.dart';
import 'sign_in_provider.dart';

/// Shows the sign-in screen until there is a session, then the tutor.
///
/// A sign-in started on the sign-in screen holds it until Nico has said
/// "Herzlich willkommen!" ([SignInScreen.onWelcomed]), so the auth stream's
/// "signed in" can't cut the welcome short. A saved session goes straight to the
/// tutor.
///
/// Both screens show the same Nico ([TutorPresence]) in the same place
/// (`TutorStage`). After the welcome the sign-in screen clears its words
/// away and hands him over: the tutor screen takes its place in the same
/// frame, with his face exactly as it was, and only the tutor's controls
/// come in. Any other change (signing out, a welcome that ended without a
/// session) fades one screen out and the next in, over the same wash.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _auth = AuthService.instance;

  /// Nico, on whichever screen shows.
  final _nico = TutorPresence();

  /// True from the moment a sign-in starts on the sign-in screen until its
  /// welcome has played. Set before signing in, so it's already up when the
  /// auth stream reports the new session.
  bool _welcoming = false;

  /// Bumped to start the sign-in screen afresh if a welcome ends without a
  /// session after all.
  int _attempt = 0;

  /// The sign-in screen has cleared itself away for the tutor: the switch
  /// this brings about hands Nico over at once.
  bool _handOver = false;

  Future<bool> _signIn(SignInProvider provider) async {
    setState(() => _welcoming = true);
    try {
      final signedIn = await _auth.signIn(provider);
      if (!signedIn && mounted) setState(() => _welcoming = false);
      return signedIn;
    } catch (_) {
      if (mounted) setState(() => _welcoming = false);
      rethrow;
    }
  }

  void _welcomed() {
    setState(() {
      _welcoming = false;
      if (_auth.session == null) {
        _attempt++;
      } else {
        _handOver = true;
      }
    });
    // Only this switch hands over; any later one fades.
    WidgetsBinding.instance.addPostFrameCallback((_) => _handOver = false);
  }

  @override
  void dispose() {
    _nico.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: _auth.changes,
      builder: (context, snapshot) {
        final session = snapshot.data?.session ?? _auth.session;
        return AmbientWash(
          child: PageSwitch(
            handOver: _handOver,
            child: session == null || _welcoming
                ? SignInScreen(
                    key: ValueKey('sign-in-$_attempt'),
                    presence: _nico,
                    onSignIn: _signIn,
                    onWelcomed: _welcomed,
                  )
                : LiveTutorScreen(
                    key: const ValueKey('tutor'),
                    presence: _nico,
                    onSignOut: _auth.signOut,
                  ),
          ),
        );
      },
    );
  }
}
