import 'package:flutter_test/flutter_test.dart';
import 'package:german_tutor_mobile/auth/auth_service.dart';
import 'package:german_tutor_mobile/auth/secure_session_storage.dart';
import 'package:german_tutor_mobile/data/secrets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The Supabase session in the Keychain/Keystore (SecureSessionStorage):
/// kept there, moved from plaintext SharedPreferences once, forgotten when
/// an earlier install left it behind.
void main() {
  const legacyKey = 'sb-axfgwkyfmlxxudolecuf-auth-token';
  late MemorySecretStore secrets;

  setUp(() {
    secrets = MemorySecretStore();
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  SecureSessionStorage storage() => SecureSessionStorage(
    legacyKey: legacyKey,
    secrets: secrets,
    fresh: FreshInstall(secrets: secrets),
  );

  test('the key is supabase_flutter\'s own', () {
    expect(
      AuthService.sessionKeyFor('https://axfgwkyfmlxxudolecuf.supabase.co'),
      legacyKey,
    );
  });

  test('a session is kept, read and removed in secure storage', () async {
    final s = storage();
    await s.initialize();
    expect(await s.hasAccessToken(), isFalse);
    await s.persistSession('{"access_token": "a"}');
    expect(await s.hasAccessToken(), isTrue);
    expect(await s.accessToken(), '{"access_token": "a"}');
    expect(secrets.values.keys, [SecureSessionStorage.key]);
    await s.removePersistedSession();
    expect(await s.hasAccessToken(), isFalse);
  });

  test('a session in plaintext SharedPreferences moves over once', () async {
    SharedPreferences.setMockInitialValues({
      legacyKey: '{"access_token": "old"}',
    });
    // This install has run before: its secrets are its own.
    await SharedPreferencesAsync().setBool(FreshInstall.flag, true);
    final s = storage();
    await s.initialize();
    expect(await s.accessToken(), '{"access_token": "old"}');
    expect(
      (await SharedPreferences.getInstance()).getString(legacyKey),
      isNull,
      reason: 'no plaintext copy left',
    );
  });

  test(
    'an earlier install\'s session (iOS keeps the Keychain) is forgotten',
    () async {
      secrets.values[SecureSessionStorage.key] =
          '{"access_token": "from before"}';
      final s = storage();
      await s.initialize();
      expect(await s.hasAccessToken(), isFalse);
    },
  );
}
