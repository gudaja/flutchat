import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Uruchomienie polecenia; w testach zastępowane atrapą.
typedef CommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Czy można bezpiecznie użyć systemowego magazynu haseł.
///
/// Na Linuksie wtyczka flutter_secure_storage zgłasza błąd libsecret wyjątkiem C++, a silnik
/// Fluttera 3.50 eksportuje własny `_Unwind_RaiseException`, więc taki wyjątek kończy cały
/// program (abort) zamiast wrócić do Darta. Dlatego przed pierwszym użyciem sprawdzamy przez
/// D-Bus, że Secret Service działa, a domyślna kolekcja istnieje i jest odblokowana.
///
/// Wynik jest jeden na całe uruchomienie: blokada aplikacji i sesje muszą widzieć ten sam
/// magazyn. Osobne pytania przy wolno wstającym Secret Service dawały sesje z magazynu
/// i „niedostępny” zapis blokady, czyli aplikację bez kodu.
Future<bool> systemSecretStoreUsable() => _usable ??= Platform.isLinux
    ? linuxSecretServiceUsable(secretStoreCommands)
    : Future.value(true);

Future<bool>? _usable;

/// Polecenia sprawdzenia; testy podstawiają atrapę.
@visibleForTesting
CommandRunner secretStoreCommands = Process.run;

Future<bool> linuxSecretServiceUsable(CommandRunner run) async {
  const bus = ['--dest=org.freedesktop.DBus', '/org/freedesktop/DBus'];
  const name = 'string:org.freedesktop.secrets';

  Future<String?> call(List<String> arguments, {int timeoutMs = 2000}) async {
    try {
      final result = await run('dbus-send', [
        '--session',
        '--print-reply=literal',
        '--reply-timeout=$timeoutMs',
        ...arguments,
      ]).timeout(Duration(milliseconds: timeoutMs + 1000));
      return result.exitCode == 0 ? '${result.stdout}' : null;
      // Brak dbus-send (ProcessException) albo brak odpowiedzi: nie ryzykujemy.
    } on Exception {
      return null;
    }
  }

  Future<bool> hasOwner() async =>
      _isTrue(await call([...bus, 'org.freedesktop.DBus.NameHasOwner', name]));

  if (!await hasOwner()) {
    // Usługa może startować na żądanie (np. gnome-keyring przez aktywację D-Bus).
    final started = await call([
      ...bus,
      'org.freedesktop.DBus.StartServiceByName',
      name,
      'uint32:0',
    ], timeoutMs: 5000);
    if (started == null || !await hasOwner()) return false;
  }
  // Zablokowana albo brakująca kolekcja oznacza okno dialogowe, a jego anulowanie
  // to znów wyjątek w wtyczce; wtedy zostajemy przy pamięci.
  final locked = await call([
    '--dest=org.freedesktop.secrets',
    '/org/freedesktop/secrets/aliases/default',
    'org.freedesktop.DBus.Properties.Get',
    'string:org.freedesktop.Secret.Collection',
    'string:Locked',
  ]);
  return _isFalse(locked);
}

final _boolean = RegExp(r'\bboolean\s+(true|false)\b');

bool _isTrue(String? reply) => _boolean.firstMatch(reply ?? '')?[1] == 'true';

bool _isFalse(String? reply) => _boolean.firstMatch(reply ?? '')?[1] == 'false';

/// Sprawdza magazyn od nowa, bez wyniku zapamiętanego przy starcie ([systemSecretStoreUsable]).
/// Tylko dla kluczy baz przed „Spróbuj ponownie”: sesje i blokada zostają przy wyniku
/// z początku uruchomienia.
Future<bool> recheckSystemSecretStore() => Platform.isLinux
    ? linuxSecretServiceUsable(secretStoreCommands)
    : Future.value(true);
