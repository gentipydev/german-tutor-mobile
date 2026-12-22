import 'dart:io' show Platform;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';
import 'secure_session_storage.dart';
import 'sign_in_provider.dart';

/// What `AuthGate` needs of sign-in: the session now and its changes, and
/// signing in and out. [AuthService] is the real one; tests stand in for it
/// (`GateHooks.auth`).
abstract interface class GateAuth {
  Session? get session;
  Stream<AuthState> get changes;
  Future<bool> signIn(SignInProvider provider);
  Future<void> signOut({bool forGood = false});
}

/// Sign-in: Google or Facebook proves who the learner is, and Supabase turns
/// that into a session whose access token the backend accepts.
///
/// The Supabase and Google settings come from `.env` (see [Env]).
class AuthService implements GateAuth {
  AuthService._();

  static final instance = AuthService._();

  static const _scopes = ['email', 'profile'];

  /// Where Supabase sends the browser back after a Facebook sign-in. The
  /// URL must be listed in Supabase under Authentication → URL
  /// Configuration → Redirect URLs.
  static const _callbackScheme = 'app.germantutor.mobile';
  static const _callbackUrl = '$_callbackScheme://login-callback';

  /// Restores a saved session, if any, from the Keychain (iOS) or the
  /// Keystore (Android) ([SecureSessionStorage]). With `SIGN_IN_ALWAYS` none
  /// is saved: a session lasts until the app is closed ([Env.alwaysSignIn]).
  /// Call once before `runApp`, after [Env.load].
  static Future<void> initialize() => Supabase.initialize(
    url: Env.supabaseUrl,
    publishableKey: Env.supabasePublishableKey,
    authOptions: FlutterAuthClientOptions(
      // The Facebook sign-in reads its own callback (signInWithFacebook), so
      // Supabase shouldn't also try to read it as an incoming link.
      detectSessionInUri: false,
      persistSession: !Env.alwaysSignIn,
      // A storage given here is used even with persistSession off, so only
      // when sessions are kept.
      localStorage: Env.alwaysSignIn
          ? null
          : SecureSessionStorage(legacyKey: sessionKeyFor(Env.supabaseUrl)),
    ),
  );

  /// supabase_flutter's own key for the session (`sb-<project ref>-auth-token`).
  static String sessionKeyFor(String supabaseUrl) =>
      'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token';

  GoTrueClient get _auth => Supabase.instance.client.auth;
  Future<void>? _google;

  @override
  Session? get session => _auth.currentSession;
  @override
  Stream<AuthState> get changes => _auth.onAuthStateChange;

  /// The signed-in learner's first name from their Google or Facebook
  /// profile, for a greeting. Null when signed out or when it gave no name.
  String? get firstName => firstNameOf(_auth.currentUser?.userMetadata);

  /// The first word of the profile's `full_name` (or `name`), at most 60
  /// characters: the same rule as the backend's `first_name()`.
  static String? firstNameOf(Map<String, dynamic>? metadata) {
    final name = metadata?['full_name'] ?? metadata?['name'];
    if (name is! String) return null;
    final words = name.trim().split(RegExp(r'\s+'));
    final first = words.first;
    if (first.isEmpty) return null;
    return first.length > 60 ? first.substring(0, 60) : first;
  }

  /// Signs in with [provider]. Returns false if the learner backed out.
  @override
  Future<bool> signIn(SignInProvider provider) => switch (provider) {
    SignInProvider.google => signInWithGoogle(),
    SignInProvider.facebook => signInWithFacebook(),
  };

  /// Opens Facebook's sign-in in the system's secure browser sheet, through
  /// Supabase's OAuth, and signs in with the code it sends back. Returns
  /// false if the learner closed the sheet or said "Not now".
  ///
  /// No Facebook SDK: Supabase holds the Facebook app's secret and talks to
  /// Facebook itself. It asks for the learner's email by default.
  Future<bool> signInWithFacebook() async {
    final oauth = await _auth.getOAuthSignInUrl(
      provider: OAuthProvider.facebook,
      redirectTo: _callbackUrl,
    );
    final String callback;
    try {
      callback = await FlutterWebAuth2.authenticate(
        url: oauth.url,
        callbackUrlScheme: _callbackScheme,
      );
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') return false;
      rethrow;
    }
    try {
      await _auth.getSessionFromUrl(Uri.parse(callback));
    } on AuthException catch (e) {
      if (e.code == 'access_denied') return false;
      rethrow;
    }
    return true;
  }

  /// Shows Google's account picker and signs in. Returns false if the
  /// learner closed it.
  Future<bool> signInWithGoogle() async {
    await _initGoogle();
    final google = GoogleSignIn.instance;
    try {
      final account = await google.authenticate(scopeHint: _scopes);
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthException('Google did not return an ID token.');
      }
      // Supabase checks the ID token's access-token hash, when it has one,
      // against this.
      final authz =
          await account.authorizationClient.authorizationForScopes(_scopes) ??
          await account.authorizationClient.authorizeScopes(_scopes);
      await _auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: authz.accessToken,
      );
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
  }

  /// Signs out of Supabase and Google side by side. Supabase drops the local
  /// session (and reports "signed out") the moment this is called; what
  /// takes time is the server revoking it, and Google.
  ///
  /// [forGood]: their account is deleted, so the app gives back its access to
  /// their Google account too.
  @override
  Future<void> signOut({bool forGood = false}) async {
    // Awaited here, so the future is a plain Future<void> (Future.wait's
    // own is a Future<List<void>>, which breaks a caller's `timeout`).
    await Future.wait([_signOutSupabase(), _signOutGoogle(forGood)]);
  }

  Future<void> _signOutSupabase() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // The local session is already gone; only the server call failed.
    }
  }

  Future<void> _signOutGoogle(bool forGood) async {
    try {
      await _initGoogle();
      final google = GoogleSignIn.instance;
      await (forGood ? google.disconnect() : google.signOut());
    } catch (_) {
      // Best effort: the Supabase session is what the app runs on.
    }
  }

  /// A current access token for the backend, refreshed first if it has
  /// expired. Null when signed out.
  Future<String?> accessToken() async {
    var session = _auth.currentSession;
    if (session == null) return null;
    if (session.isExpired) {
      session = (await _auth.refreshSession()).session;
    }
    return session?.accessToken;
  }

  /// A new access token, refreshed now (the backend didn't take the last
  /// one). Null when signed out.
  Future<String?> refreshedToken() async {
    if (_auth.currentSession == null) return null;
    return (await _auth.refreshSession()).session?.accessToken;
  }

  /// On iOS the Google SDK must get a client ID: without one it throws a
  /// native exception Dart can't catch, and the app dies. [Env.load] refuses
  /// to start without GOOGLE_IOS_CLIENT_ID, so it's always set here.
  Future<void> _initGoogle() => _google ??= GoogleSignIn.instance.initialize(
    clientId: Platform.isIOS ? Env.googleIosClientId : null,
    serverClientId: Env.googleWebClientId,
  );
}
