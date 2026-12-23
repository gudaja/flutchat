import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/src/preferences.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Preferencje i własny status (f4-pokoje): `/me` po połączeniu, zmiany na żywo, zmiany
/// własne od razu z wycofaniem po błędzie, pamięć w bazie konta.
void main() {
  late Harness h;

  PreferencesRepository prefs() => h.account.preferences;

  Me withPrefs(Json preferences) =>
      testMe.copyWith(settings: {'preferences': preferences});

  setUp(() {
    h = Harness();
    h.server.meValue = withPrefs({
      'sidebarSortby': 'activity',
      'sendOnEnter': 'normal',
    }).copyWith(status: UserPresence.online);
  });

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  test('po połączeniu z /me; każde połączenie pobiera od nowa', () async {
    expect(prefs().preferences, UserPreferences.empty);
    final seen = Recorder(prefs().watchPreferences());
    await h.connect();
    expect(h.server.meCalls, 1);
    expect(prefs().preferences.sortBy, RoomSortBy.activity);
    expect(prefs().status, const OwnStatus());

    // Zmiana z innego urządzenia w czasie przerwy nie przychodzi zdarzeniem.
    h.realtime.disconnect();
    h.server.meValue = withPrefs({'sidebarSortby': 'alphabetical'});
    h.realtime.connect();
    await h.idle();
    await pumpEventQueue();
    expect(h.server.meCalls, 2);
    expect(prefs().preferences.sortBy, RoomSortBy.alphabetical);
    expect(seen.values.map((p) => p.sortBy), [
      RoomSortBy.activity,
      RoomSortBy.activity,
      RoomSortBy.alphabetical,
    ]);
    expect(seen.values.first, UserPreferences.empty);
    await seen.cancel();
  });

  test('błąd /me nie przerywa pracy', () async {
    h.server.meError = const RcNetworkException('brak sieci');
    await h.connect();
    await pumpEventQueue();
    expect(prefs().preferences, UserPreferences.empty);
    await expectLater(prefs().refresh(), throwsA(isA<RcNetworkException>()));
  });

  test('zmiany na żywo: klucze z kropkami i cały obiekt', () async {
    await h.connect();
    await pumpEventQueue();
    h.realtime.emit(
      const OwnUserChanged({'settings.preferences.sidebarShowUnread': true}),
    );
    expect(prefs().preferences.showUnread, isTrue);
    expect(prefs().preferences.sortBy, RoomSortBy.activity);
    h.realtime.emit(
      const OwnUserChanged({
        'settings': {
          'preferences': {'clockMode': 2},
        },
      }),
    );
    expect(prefs().preferences.clockMode, ClockMode.h24);
    expect(prefs().preferences.raw, {'clockMode': 2});
    h.realtime.emit(
      const OwnUserChanged({'status': 'busy', 'statusText': 'Spotkanie'}),
    );
    expect(
      prefs().status,
      const OwnStatus(presence: UserPresence.busy, text: 'Spotkanie'),
    );
    h.realtime.emit(const OwnUserChanged({'name': 'Ktoś'}));
    expect(prefs().preferences.raw, {'clockMode': 2});
  });

  test('zmiana własna od razu, potem potwierdzona zdarzeniem', () async {
    await h.connect();
    await pumpEventQueue();
    final gate = Completer<void>();
    h.server.gates['setPreferences'] = gate.future;
    final saving = prefs().updatePreferences({'sidebarSortby': 'alphabetical'});
    await pumpEventQueue();
    expect(prefs().preferences.sortBy, RoomSortBy.alphabetical);
    gate.complete();
    await saving;
    expect(prefs().preferences.sortBy, RoomSortBy.alphabetical);
    expect(h.server.meValue.preferences['sidebarSortby'], 'alphabetical');
  });

  test(
    'błąd: wraca poprzednia wartość, zdarzenie z międzyczasu zostaje',
    () async {
      await h.connect();
      await pumpEventQueue();
      final gate = Completer<void>();
      h.server
        ..gates['setPreferences'] = gate.future
        ..fail('setPreferences', const RcNetworkException('x'));
      final saving = prefs().updatePreferences({
        'sidebarSortby': 'alphabetical',
        'sendOnEnter': 'alternative',
      });
      await pumpEventQueue();
      expect(prefs().preferences.sendOnEnter, SendOnEnter.alternative);
      h.realtime.emit(
        const OwnUserChanged({'settings.preferences.sendOnEnter': 'desktop'}),
      );
      expect(
        prefs().preferences.sendOnEnter,
        SendOnEnter.alternative,
        reason: 'zmiana w toku leży na wierzchu',
      );
      gate.complete();
      await expectLater(saving, throwsA(isA<RcNetworkException>()));
      expect(prefs().preferences.sortBy, RoomSortBy.activity);
      expect(prefs().preferences.sendOnEnter, SendOnEnter.desktop);
    },
  );

  test(
    'odpowiedź na własną zmianę nie cofa nowszej zmiany z innego urządzenia',
    () async {
      await h.connect();
      await pumpEventQueue();
      final response = Completer<void>();
      h.server.responseGates['setPreferences'] = response.future;
      final saving = prefs().updatePreferences({
        'sidebarSortby': 'alphabetical',
      });
      await pumpEventQueue();
      await pumpEventQueue();
      // Serwer już zapisał (zdarzenie przyszło), a inne urządzenie od razu zmieniło.
      h.realtime.emit(
        const OwnUserChanged({
          'settings.preferences.sidebarSortby': 'activity',
        }),
      );
      response.complete();
      await saving;
      expect(prefs().preferences.sortBy, RoomSortBy.activity);

      final status = Completer<void>();
      h.server.responseGates['setStatus'] = status.future;
      final setting = prefs().setStatus(UserPresence.busy);
      await pumpEventQueue();
      await pumpEventQueue();
      h.realtime.emit(const OwnUserChanged({'status': 'away'}));
      status.complete();
      await setting;
      expect(prefs().status.presence, UserPresence.away);
    },
  );

  test('spóźnione /me po połączeniu nie cofa zmian, które przyszły w trakcie', () async {
    await h.connect();
    await pumpEventQueue();
    final gate = Completer<void>();
    h.server.meGate = gate.future;
    h.realtime
      ..disconnect()
      ..connect();
    await pumpEventQueue();
    expect(h.server.meCalls, 2);
    // /me już odczytane na serwerze; potem zmiany z innego urządzenia i własna.
    h.realtime
      ..emit(
        const OwnUserChanged({
          'settings.preferences.sidebarSortby': 'alphabetical',
        }),
      )
      ..emit(const OwnUserChanged({'status': 'busy', 'statusText': 'Tu'}));
    await prefs().updatePreferences({'sendOnEnter': 'alternative'});
    gate.complete();
    await h.idle();
    await pumpEventQueue();
    expect(prefs().preferences.sortBy, RoomSortBy.alphabetical);
    expect(prefs().preferences.sendOnEnter, SendOnEnter.alternative);
    expect(
      prefs().status,
      const OwnStatus(presence: UserPresence.busy, text: 'Tu'),
    );
  });

  test('status: od razu, po błędzie wraca; opis zostaje bez text', () async {
    await h.connect();
    await pumpEventQueue();
    final statuses = Recorder(prefs().watchStatus());
    await pumpEventQueue();
    await prefs().setStatus(UserPresence.away, text: 'Zaraz wracam');
    expect(
      prefs().status,
      const OwnStatus(presence: UserPresence.away, text: 'Zaraz wracam'),
    );
    await prefs().setStatus(UserPresence.busy);
    expect(prefs().status.text, 'Zaraz wracam');
    expect(h.server.calls.where((c) => c.startsWith('setStatus')), [
      'setStatus away Zaraz wracam',
      'setStatus busy',
    ]);

    h.server.fail('setStatus', const RcForbiddenException('nie'));
    await expectLater(
      prefs().setStatus(UserPresence.offline, text: ''),
      throwsA(isA<RcForbiddenException>()),
    );
    expect(prefs().status.presence, UserPresence.busy);
    await pumpEventQueue();
    expect(statuses.values.map((s) => s.presence), [
      UserPresence.online,
      UserPresence.away,
      UserPresence.busy,
      UserPresence.offline,
      UserPresence.busy,
    ]);
    await statuses.cancel();
  });

  test('wipe zapomina preferencje', () async {
    await h.connect();
    await pumpEventQueue();
    expect(prefs().preferences.raw, isNotEmpty);
    await h.account.wipe();
    expect(prefs().preferences, UserPreferences.empty);
  });

  group('pamięć w bazie konta', () {
    late Directory dir;
    late File file;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      dir = await Directory.systemTemp.createTemp('rc_data_prefs');
      file = File('${dir.path}/konto.sqlite');
    });

    tearDown(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = false;
      await dir.delete(recursive: true);
    });

    test('kolejne otwarcie startuje z zapamiętanych, bez sieci', () async {
      final first = Harness(executor: NativeDatabase(file));
      first.server.meValue = withPrefs({'sidebarSortby': 'alphabetical'});
      await first.connect();
      await pumpEventQueue();
      first.realtime.emit(
        const OwnUserChanged({'settings.preferences.clockMode': 1}),
      );
      await first.dispose();
      expect(first.errors, isEmpty);

      final second = Harness(executor: NativeDatabase(file));
      final restored = await second.account.preferences
          .watchPreferences()
          .firstWhere((p) => p.raw.isNotEmpty);
      expect(restored.sortBy, RoomSortBy.alphabetical);
      expect(restored.clockMode, ClockMode.h12);
      expect(second.server.meCalls, 0);
      await second.dispose();
      expect(second.errors, isEmpty);
    });
  });

  group('preferenceChanges', () {
    test('klucze z kropkami, usunięte jako null', () {
      final changes = preferenceChanges({
        'settings.preferences.sidebarSortby': 'alphabetical',
        'settings.preferences.clockMode': null,
        'status': 'online',
      })!;
      expect(changes.replace, isFalse);
      expect(changes.values, {
        'sidebarSortby': 'alphabetical',
        'clockMode': null,
      });
    });

    test('cały obiekt zastępuje; bez preferencji null', () {
      final whole = preferenceChanges({
        'settings.preferences': {'a': 1},
      })!;
      expect(whole.replace, isTrue);
      expect(whole.values, {'a': 1});
      final nested = preferenceChanges({
        'settings': {
          'preferences': {'b': 2},
          'profile': <String, Object?>{},
        },
      })!;
      expect(nested.replace, isTrue);
      expect(nested.values, {'b': 2});
      expect(preferenceChanges({'name': 'x'}), isNull);
      expect(
        preferenceChanges({
          'settings': {'profile': <String, Object?>{}},
        }),
        isNull,
      );
    });
  });
}
