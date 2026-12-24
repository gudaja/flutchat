import 'dart:io';

import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../storage/secret_store_check_test.dart' show FakeDbus;

class _Storage extends Fake implements FlutterSecureStorage {
  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => const {};
}

void main() {
  test('blokada i sesje dostają ten sam wynik sprawdzenia magazynu haseł', () async {
    // Secret Service wstaje z opóźnieniem: pierwsze pytanie (zapis blokady) nie
    // dostaje odpowiedzi, a następne (sesje) już tak. Sesje wczytane z magazynu przy
    // „niedostępnej” blokadzie otwierały aplikację bez kodu.
    final dbus = FakeDbus(hasOwner: false);
    secretStoreCommands = dbus.call;
    final lock = SecureAppLockStore(storage: _Storage());
    final sessions = SecureSessionStore(storage: _Storage());

    final lockAvailable = await lock.available;
    dbus.hasOwner = true;
    await sessions.readAll();
    expect(sessions.isPersistent, lockAvailable);
  }, skip: !Platform.isLinux);
}
