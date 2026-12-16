import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/secrets.dart';

/// Where supabase_flutter keeps the learner's session between launches: the
/// Keychain (iOS) or the Keystore-backed storage (Android), not plaintext
/// SharedPreferences ([DeviceSecretStore] says how). Used only when sessions
/// are kept at all (`SIGN_IN_ALWAYS` off).
///
/// A session kept in SharedPreferences by an earlier version
/// ([legacyKey], supabase_flutter's own key) moves here once and is deleted
/// there. Secrets an earlier install left behind (iOS keeps the Keychain
/// when the app is deleted) are forgotten first ([FreshInstall]), so a
/// reinstalled app starts signed out.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({
    required this.legacyKey,
    SecretStore? secrets,
    FreshInstall? fresh,
    Future<SharedPreferences> Function()? legacy,
  }) : _secrets = secrets ?? const DeviceSecretStore(),
       _fresh = fresh ?? FreshInstall.shared,
       _legacy = legacy ?? SharedPreferences.getInstance;

  /// supabase_flutter's SharedPreferences key (`sb-<project ref>-auth-token`).
  final String legacyKey;
  final SecretStore _secrets;
  final FreshInstall _fresh;
  final Future<SharedPreferences> Function() _legacy;

  static const key = FreshInstall.sessionKey;

  @override
  Future<void> initialize() async {
    await _fresh.settle();
    try {
      final prefs = await _legacy();
      final old = prefs.getString(legacyKey);
      if (old != null) {
        if (await _secrets.read(key) == null) await _secrets.write(key, old);
        await prefs.remove(legacyKey);
      }
    } catch (e) {
      debugPrint('SecureSessionStorage: the old session wasn\'t moved: $e');
    }
  }

  @override
  Future<bool> hasAccessToken() async => await _read() != null;

  @override
  Future<String?> accessToken() => _read();

  @override
  Future<void> persistSession(String persistSessionString) =>
      _secrets.write(key, persistSessionString);

  @override
  Future<void> removePersistedSession() => _secrets.delete(key);

  Future<String?> _read() async {
    try {
      return await _secrets.read(key);
    } catch (e) {
      // A store that can't be read any more (a reset Keystore): signed out.
      debugPrint('SecureSessionStorage: $e');
      return null;
    }
  }
}
