import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Pamięć ustawień publicznych i uprawnień w bazie konta (praca bez sieci).
void main() {
  late Directory dir;
  late File file;
  final opened = <Harness>[];

  setUp(() async {
    // Kolejne konta otwierają po kolei ten sam plik bazy.
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    dir = await Directory.systemTemp.createTemp('rc_data_cache');
    file = File('${dir.path}/konto.sqlite');
  });

  tearDown(() async {
    for (final h in opened) {
      await h.dispose();
    }
    opened.clear();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
    await dir.delete(recursive: true);
  });

  /// Konto na pliku bazy, po wczytaniu pamięci.
  Future<Harness> open() async {
    final h = Harness(executor: NativeDatabase(file));
    opened.add(h);
    await h.account.cacheRestored;
    return h;
  }

  Future<void> close(Harness h) async {
    opened.remove(h);
    expect(h.errors, isEmpty);
    await h.dispose();
  }

  test('ustawienia i uprawnienia są dostępne po ponownym otwarciu', () async {
    final first = await open();
    expect(first.account.cachedPermissions, isNull);
    first.account
      ..replaceSettings(
        const ServerSettings({
          'UI_Use_Real_Name': true,
          'Message_MaxAllowedSize': 300,
          'Assets_logo': {'defaultUrl': 'images/logo/logo.svg'},
          'Hide_System_Messages': ['uj', 'ul'],
          'Site_Name': null,
        }),
      )
      ..cachePermissions({
        'edit-message': {'admin', 'owner'},
        'post-readonly': {},
      });
    await close(first);

    final second = await open();
    final settings = await second.account.watchSettings().first;
    expect(settings.values, {
      'UI_Use_Real_Name': true,
      'Message_MaxAllowedSize': 300,
      'Assets_logo': {'defaultUrl': 'images/logo/logo.svg'},
      'Hide_System_Messages': ['uj', 'ul'],
      'Site_Name': null,
    });
    expect(second.account.settings.useRealName, isTrue);
    expect(second.account.cachedPermissions, {
      'edit-message': {'admin', 'owner'},
      'post-readonly': <String>{},
    });
    await close(second);
  });

  test('zmiana ustawienia na żywo też jest zapamiętana', () async {
    final first = await open();
    first.account.replaceSettings(
      const ServerSettings({'Message_MaxAllowedSize': 300, 'Site_Name': 'A'}),
    );
    await first.connect();
    first.realtime
      ..emit(const ServerSettingChanged('Message_MaxAllowedSize', 42))
      ..emit(
        ServerSettingChanged(
          'Custom_Date',
          DateTime.utc(2026, 12, 22, 20, 47, 38),
        ),
      );
    await first.idle();
    expect(first.account.settings.maxMessageLength, 42);
    await close(first);

    final second = await open();
    expect(second.account.settings.values, {
      'Message_MaxAllowedSize': 42,
      'Site_Name': 'A',
      'Custom_Date': '2026-12-22T20:47:38.000Z',
    });
    await close(second);
  });

  test('świeże dane zastępują zapamiętane w całości', () async {
    final first = await open();
    first.account
      ..replaceSettings(const ServerSettings({'a': 1, 'b': 2}))
      ..cachePermissions({
        'x': {'user'},
        'y': {'admin'},
      });
    await close(first);

    final second = await open();
    final seen = Recorder(second.account.watchSettings());
    second.account
      ..replaceSettings(const ServerSettings({'a': 3}))
      ..cachePermissions({
        'x': {'owner'},
      });
    await pumpEventQueue();
    expect(seen.values.map((s) => s.values), [
      {'a': 1, 'b': 2},
      {'a': 3},
    ]);
    await seen.cancel();
    await close(second);

    final third = await open();
    expect(third.account.settings.values, {'a': 3});
    expect(third.account.cachedPermissions, {
      'x': {'owner'},
    });
    await close(third);
  });

  test('świeże dane sprzed wczytania pamięci nie są nadpisywane', () async {
    final first = await open();
    first.account
      ..replaceSettings(const ServerSettings({'a': 1}))
      ..cachePermissions({
        'x': {'user'},
      });
    await close(first);

    final h = Harness(executor: NativeDatabase(file));
    opened.add(h);
    h.account
      ..replaceSettings(const ServerSettings({'a': 2}))
      ..cachePermissions({
        'x': {'admin'},
      });
    await h.account.cacheRestored;
    expect(h.account.settings.values, {'a': 2});
    expect(h.account.cachedPermissions, {
      'x': {'admin'},
    });
    await close(h);
  });

  test('wipe usuwa zapamiętane ustawienia i uprawnienia', () async {
    final first = await open();
    first.account
      ..replaceSettings(const ServerSettings({'a': 1}))
      ..cachePermissions({
        'x': {'user'},
      });
    await first.account.wipe();
    expect(first.account.cachedPermissions, isNull);
    // Spóźniony zapis po wylogowaniu niczego nie przywraca.
    first.account.replaceSettings(const ServerSettings({'b': 2}));
    await close(first);

    final second = await open();
    expect(second.account.settings.values, {
      'UI_Use_Real_Name': false,
    }, reason: 'ustawienia z konstruktora, bez pamięci');
    expect(second.account.cachedPermissions, isNull);
    await close(second);
  });

  test('błąd odczytu bazy nie przerywa pracy konta', () async {
    // Katalog w miejscu pliku: bazy nie da się otworzyć.
    final h = Harness(executor: NativeDatabase(File(dir.path)));
    await h.account.cacheRestored;
    expect(h.errors, isNotEmpty);
    expect(h.account.settings.values, {'UI_Use_Real_Name': false});
    expect(h.account.cachedPermissions, isNull);
    // Świeże dane działają mimo braku bazy; błąd zapisu idzie do onError.
    h.account.replaceSettings(const ServerSettings({'a': 1}));
    expect(h.account.settings.values, {'a': 1});
    h.errors.clear();
    try {
      await h.dispose();
    } on Object {
      // Zamknięcie bazy, której nie udało się otworzyć, może zgłosić ten sam błąd.
    }
  });
}
