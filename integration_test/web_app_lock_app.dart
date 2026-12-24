/// Wejście do sprawdzenia blokady i magazynu sesji w przeglądarce (headless Chrome przez CDP):
/// `flutter build web -t integration_test/web_app_lock_app.dart -o <katalog>`, potem
/// `python3 test/helpers/web_app_lock_check.py <katalog>`.
///
/// Prawdziwy `SecureAppLockStore` i `SecureSessionStore` (WebCrypto i localStorage karty).
/// Strona wystawia funkcje `f36*` (obietnice), a każda zmiana wypisuje w konsoli
/// `F36 {json}` ze stanem blokady.
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutchat/src/app_lock/app_lock_controller.dart';
import 'package:flutchat/src/app_lock/app_lock_store.dart';
import 'package:flutchat/src/storage/secure_session_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rc_core/rc_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Mało przebiegów PBKDF2: algorytm i zapis te same, próba szybsza.
  final lock = AppLockController(store: SecureAppLockStore(), iterations: 1000);
  final sessions = SecureSessionStore();
  await lock.load();

  Map<String, Object?> state() => {
    'status': lock.status.name,
    'available': lock.available,
    'enabled': lock.enabled,
    'unreadable': lock.unreadable,
    'corrupted': lock.corrupted,
    'failures': lock.failures,
    'wait': lock.retryAt?.difference(lock.now).inSeconds,
    'sessionsPersistent': sessions.isPersistent,
  };
  void report(String step, [Map<String, Object?> extra = const {}]) =>
      debugPrint('F36 ${jsonEncode({'step': step, ...state(), ...extra})}');

  JSPromise<JSString> run(
    String step,
    Future<Map<String, Object?>> Function() action,
  ) => () async {
    Map<String, Object?> extra;
    try {
      extra = await action();
    } on Object catch (error) {
      extra = {'error': error.runtimeType.toString()};
    }
    report(step, extra);
    return jsonEncode({'step': step, ...state(), ...extra}).toJS;
  }().toJS;

  globalContext
    ..['f36Status'] = (() => run('status', () async => {})).toJS
    ..['f36SetPin'] = ((JSString pin) => run('setPin', () async {
      await lock.setPin(pin.toDart);
      return {};
    })).toJS
    ..['f36Unlock'] = ((JSString pin) => run('unlock', () async {
      final result = await lock.unlock(pin.toDart);
      return {
        'result': switch (result) {
          Unlocked() => 'Unlocked',
          WrongPin() => 'WrongPin',
          MustWait() => 'MustWait',
        },
      };
    })).toJS
    ..['f36Lock'] = (() => run('lock', () async {
      lock.lockNow();
      return {};
    })).toJS
    ..['f36SaveSession'] = (() => run('saveSession', () async {
      await sessions.write(
        Session(
          baseUrl: Uri.parse('https://chat.example.com'),
          userId: 'u1',
          authToken: 'probny-token',
          me: const Me(id: 'u1', username: 'anna'),
        ),
      );
      return {};
    })).toJS
    ..['f36ReadSessions'] = (() => run('readSessions', () async {
      final all = await sessions.readAll();
      return {'sessions': all.length};
    })).toJS;
  report('start', {
    'secureContext': globalContext['isSecureContext']?.dartify(),
  });
  runApp(const MaterialApp(title: 'flutchat', home: SizedBox.expand()));
}
