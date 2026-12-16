import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A few secret strings: the database's key and the Supabase session.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// The phone's Keychain (iOS) or Keystore-backed storage (Android).
///
/// iOS: readable after the first unlock since a restart (so a session can be
/// refreshed with the screen locked), never synced or restored onto another
/// device (`…_this_device`). Android: flutter_secure_storage's own ciphers
/// (RSA-OAEP for the key, AES-GCM for the values, the key in the Keystore);
/// a value it can no longer read is dropped (`resetOnError`), which signs the
/// learner out and starts the database afresh, never crashes.
class DeviceSecretStore implements SecretStore {
  const DeviceSecretStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    aOptions: AndroidOptions(),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// In memory (tests).
class MemorySecretStore implements SecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// iOS keeps Keychain items after the app is deleted; files and
/// SharedPreferences go with it. On the first start after an install, the
/// secrets an earlier install left (an old session, an old database key)
/// are forgotten, so a reinstalled app starts signed out and afresh.
class FreshInstall {
  FreshInstall({this._prefs, SecretStore? secrets})
    : _secrets = secrets ?? const DeviceSecretStore();

  /// The app's own: the database and the session both ask it first.
  static final shared = FreshInstall();

  static const flag = 'sprechi.installed';

  /// Every secret the app keeps.
  static const sessionKey = 'sprechi.session';
  static const databaseKey = 'sprechi.db.key';
  static const keys = {sessionKey, databaseKey};

  SharedPreferencesAsync? _prefs;
  final SecretStore _secrets;
  Future<void>? _done;

  /// Forgets an earlier install's secrets, once, before any is read.
  Future<void> settle() => _done ??= () async {
    try {
      final prefs = _prefs ??= SharedPreferencesAsync();
      if (await prefs.getBool(flag) == true) return;
      for (final key in keys) {
        await _secrets.delete(key);
      }
      await prefs.setBool(flag, true);
    } catch (_) {
      // A store that can't be reached (a test without plugins): nothing to
      // forget, and nothing to lose.
    }
  }();
}
