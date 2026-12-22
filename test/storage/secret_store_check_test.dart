import 'dart:io';

import 'package:flutchat/src/storage/secret_store_check_io.dart';
import 'package:flutter_test/flutter_test.dart';

/// Atrapa `dbus-send`: odpowiedź zależy od wywołanej metody.
class FakeDbus {
  FakeDbus({
    this.hasOwner = true,
    this.activatable = false,
    this.locked = 'false',
    this.installed = true,
  });

  bool hasOwner;
  final bool activatable;

  /// `true`, `false` albo null, gdy nie ma domyślnej kolekcji.
  final String? locked;
  final bool installed;
  final calls = <String>[];

  Future<ProcessResult> call(String executable, List<String> arguments) async {
    expect(executable, 'dbus-send');
    expect(
      arguments,
      containsAllInOrder(['--session', '--print-reply=literal']),
    );
    if (!installed) throw const ProcessException('dbus-send', []);
    final method = arguments.firstWhere(
      (a) =>
          a.startsWith('org.freedesktop.') &&
          !a.startsWith('org.freedesktop.secrets'),
      orElse: () => '',
    );
    calls.add(method.split('.').last);
    ProcessResult ok(String out) => ProcessResult(0, 0, out, '');
    ProcessResult error(String text) => ProcessResult(0, 1, '', text);
    switch (method) {
      case 'org.freedesktop.DBus.NameHasOwner':
        return ok('   boolean $hasOwner\n');
      case 'org.freedesktop.DBus.StartServiceByName':
        if (!activatable) {
          return error('Error org.freedesktop.DBus.Error.ServiceUnknown');
        }
        hasOwner = true;
        return ok('   uint32 1\n');
      case 'org.freedesktop.DBus.Properties.Get':
        if (!hasOwner) return error('Error ServiceUnknown');
        return locked == null
            ? error('Error org.freedesktop.Secret.Error.NoSuchObject')
            : ok('   variant       boolean $locked\n');
    }
    fail('nieoczekiwane wywołanie: $arguments');
  }
}

void main() {
  test('działająca usługa z odblokowaną kolekcją', () async {
    final dbus = FakeDbus();
    expect(await linuxSecretServiceUsable(dbus.call), isTrue);
    expect(dbus.calls, ['NameHasOwner', 'Get']);
  });

  test('usługa uruchamiana na żądanie', () async {
    final dbus = FakeDbus(hasOwner: false, activatable: true);
    expect(await linuxSecretServiceUsable(dbus.call), isTrue);
    expect(dbus.calls, [
      'NameHasOwner',
      'StartServiceByName',
      'NameHasOwner',
      'Get',
    ]);
  });

  test('brak Secret Service', () async {
    final dbus = FakeDbus(hasOwner: false);
    expect(await linuxSecretServiceUsable(dbus.call), isFalse);
    expect(dbus.calls, ['NameHasOwner', 'StartServiceByName']);
  });

  test('zablokowana kolekcja', () async {
    expect(
      await linuxSecretServiceUsable(FakeDbus(locked: 'true').call),
      isFalse,
    );
  });

  test('brak domyślnej kolekcji', () async {
    expect(
      await linuxSecretServiceUsable(FakeDbus(locked: null).call),
      isFalse,
    );
  });

  test('brak polecenia dbus-send', () async {
    expect(
      await linuxSecretServiceUsable(FakeDbus(installed: false).call),
      isFalse,
    );
  });
}
