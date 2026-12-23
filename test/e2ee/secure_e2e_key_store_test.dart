import 'package:flutchat/src/e2ee/secure_e2e_key_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rc_e2ee/rc_e2ee.dart';

/// Systemowy magazyn w pamięci; może udawać brak Secret Service.
class _FakeSecureStorage extends Fake implements FlutterSecureStorage {
  final data = <String, String>{};
  bool unavailable = false;

  void _check() {
    if (unavailable) {
      throw PlatformException(code: 'Libsecret error');
    }
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    return data[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    data[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    data.remove(key);
  }
}

void main() {
  late _FakeSecureStorage system;

  SecureE2eKeyStore storeFor(String account, {bool usable = true}) =>
      SecureE2eKeyStore(
        account,
        storage: system,
        systemStoreUsable: () async => usable,
      );

  const keys = E2eLocalKeys(
    publicKey: '{"kty":"RSA","n":"pub"}',
    privateKey: '{"kty":"RSA","d":"tajny"}',
    randomPassword: 'losowe haslo',
  );

  setUp(() => system = _FakeSecureStorage());

  test('zapisuje, odczytuje i usuwa klucze konta; konta osobno', () async {
    await storeFor('konto-a').write(keys);
    await storeFor('konto-b')
        .write(const E2eLocalKeys(publicKey: 'pb', privateKey: 'kb'));

    final read = (await storeFor('konto-a').read())!;
    expect(read.publicKey, keys.publicKey);
    expect(read.privateKey, keys.privateKey);
    expect(read.randomPassword, keys.randomPassword);
    expect((await storeFor('konto-b').read())!.randomPassword, isNull);
    expect(
      system.data.keys,
      everyElement(startsWith(SecureE2eKeyStore.keyPrefix)),
    );

    await storeFor('konto-a').delete();
    expect(await storeFor('konto-a').read(), isNull);
    expect(await storeFor('konto-b').read(), isNotNull);
  });

  test('uszkodzony wpis to brak kluczy (klient poprosi o hasło)', () async {
    system.data['${SecureE2eKeyStore.keyPrefix}konto-a'] = '{"publicKey":1}';
    expect(await storeFor('konto-a').read(), isNull);
  });

  test('bez magazynu systemowego klucze są tylko w pamięci', () async {
    final store = storeFor('konto-a', usable: false);
    await store.write(keys);
    expect((await store.read())!.privateKey, keys.privateKey);
    expect(store.isPersistent, isFalse);
    expect(system.data, isEmpty);
    await store.delete();
    expect(await store.read(), isNull);
  });

  test('błąd magazynu przy zapisie: dalej w pamięci', () async {
    final store = storeFor('konto-a');
    system.unavailable = true;
    await store.write(keys);
    expect((await store.read())!.publicKey, keys.publicKey);
    expect(store.isPersistent, isFalse);
  });
}
