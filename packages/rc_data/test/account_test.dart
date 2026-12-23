import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/db/database.dart'
    show SyncMarksCompanion, migrationSteps;
import 'package:test/test.dart';

import 'support/harness.dart';

void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  group('openRoom i closeRoom', () {
    test('liczą wywołania', () async {
      h = Harness();
      h.server.addRoom('r1');
      await h.connect();

      await h.messages.openRoom('r1');
      await h.messages.openRoom('r1');
      expect(h.realtime.watched, {'r1': 1});
      expect(h.server.count('history'), 1);

      await h.messages.closeRoom('r1');
      expect(h.realtime.watched, {'r1': 1});
      await h.messages.closeRoom('r1');
      expect(h.realtime.watched, isEmpty);
      await h.messages.closeRoom('r1');
      expect(
        h.realtime.calls.where((c) => c.startsWith('unwatchRoom')),
        hasLength(1),
      );

      // Zamknięty pokój nie jest uzupełniany po ponownym połączeniu.
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      expect(h.server.count('history'), 1);
      expect(h.server.count('updatedMessages'), 0);
    });

    test('pokój otwarty przed startem jest obserwowany po starcie', () async {
      h = Harness();
      h.server.addRoom('r1');
      await h.messages.openRoom('r1');
      expect(h.realtime.watched, isEmpty);
      await h.connect();
      expect(h.realtime.watched, {'r1': 1});
      expect(h.server.count('history'), 1);
    });
  });

  test('stop zwalnia timery i subskrypcje, start je przywraca', () async {
    h = Harness(
      config: const SyncConfig(retryDelay: Duration(milliseconds: 20)),
    );
    h.server.addRoom('r1');
    await h.messages.openRoom('r1');
    for (var i = 0; i < 5; i++) {
      h.server.fail('subscriptions', const RcNetworkException('offline'));
    }
    await h.account.start();
    h.realtime.connect();
    await pumpEventQueue(times: 50);
    expect(h.server.count('subscriptions'), 1);
    expect(h.account.isIdle, isFalse); // zaplanowane ponowienie

    await h.account.stop();
    expect(h.account.isIdle, isTrue);
    expect(h.realtime.hasListeners, isFalse);
    expect(h.realtime.watched, isEmpty);
    expect(h.realtime.calls, contains('stop'));
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(h.server.count('subscriptions'), 1);

    h.server.failures.clear();
    await h.connect();
    expect(h.realtime.hasListeners, isTrue);
    expect(h.realtime.watched, {'r1': 1});
    expect(await h.rooms.watchRooms().first, hasLength(1));
  });

  test('przed pierwszą synchronizacją lista nieznana, nie pusta', () async {
    h = Harness();
    h.server.addRoom('r1');
    final gate = Completer<void>();
    h.server.gates['subscriptions'] = gate.future;
    final rooms = Recorder(h.rooms.watchRooms());
    await h.account.start();
    h.realtime.connect();
    await pumpEventQueue(times: 50);
    expect(rooms.values, isEmpty);

    gate.complete();
    await h.idle();
    expect(rooms.values.single.single.rid, 'r1');
    await rooms.cancel();
  });

  test(
    'baza z poprzedniej wersji: zapamiętana lista od razu, bez sieci',
    () async {
      h = Harness();
      await h.db
          .into(h.db.syncMarks)
          .insert(SyncMarksCompanion.insert(key: 'subscriptions', value: 1));
      expect(await h.rooms.watchRooms().first, isEmpty);
    },
  );

  test('konto bez pokoi: po synchronizacji lista pusta', () async {
    h = Harness();
    await h.connect();
    expect(await h.rooms.watchRooms().first, isEmpty);
  });

  test('wipe usuwa wszystkie dane konta', () async {
    h = Harness();
    h.server.addRoom('r1');
    h.server.post('r1', 'treść');
    await h.connect();
    await h.messages.openRoom('r1');
    h.realtime.emit(const MessageDeleted('r1', 'm00001'));
    h.server.fail('sendMessage', const RcForbiddenException('nie'));
    await h.messages.send('r1', 'nieudana');
    await h.idle();

    final timeline = Recorder(h.messages.watchTimeline('r1'));
    await h.idle();
    expect(timeline.values.last, isNotEmpty);

    await h.account.wipe();
    await pumpEventQueue();
    for (final table in h.db.allTables) {
      final rows = await h.db.select(table).get();
      expect(rows, isEmpty, reason: table.actualTableName);
    }
    expect(timeline.values.last, isEmpty);
    expect(await h.rooms.watchRoom('r1').first, isNull);
    expect(h.realtime.hasListeners, isFalse);
    await timeline.cancel();
  });

  test('ustawienia: najpierw bieżące, potem zmiany', () async {
    h = Harness();
    await h.connect();
    final settings = Recorder(h.account.watchSettings());
    await pumpEventQueue();
    expect(settings.values.single.useRealName, isFalse);
    h.realtime.emit(const ServerSettingChanged('UI_Use_Real_Name', true));
    await pumpEventQueue();
    expect(settings.values.last.useRealName, isTrue);
    expect((await h.account.watchSettings().first).useRealName, isTrue);
    await settings.cancel();
  });

  group('operacje na liście', () {
    setUp(() async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.updateSubscription(
        'r1',
        (s) => s.copyWith(alert: true, unread: 3, userMentions: 1),
      );
      await h.connect();
    });

    test('po zgodzie serwera zmiana od razu w bazie', () async {
      h.realtime.queueing = true;
      await h.rooms.markRead('r1');
      var entry = (await h.rooms.watchRoom('r1').first)!;
      expect(entry.hasUnread, isFalse);
      expect(entry.hasMention, isFalse);

      await h.rooms.setFavorite('r1', favorite: true);
      entry = (await h.rooms.watchRoom('r1').first)!;
      expect(entry.subscription.favorite, isTrue);

      await h.rooms.hide('r1');
      expect(await h.rooms.watchRooms().first, isEmpty);
      expect(await h.rooms.watchRoom('r1').first, isNotNull);
    });

    test('odmowa serwera: bez zmian', () async {
      h.server.fail('markRead', const RcForbiddenException('nie'));
      await expectLater(
        h.rooms.markRead('r1'),
        throwsA(isA<RcForbiddenException>()),
      );
      expect((await h.rooms.watchRoom('r1').first)!.subscription.unread, 3);
    });

    test('nowa rozmowa bezpośrednia', () async {
      h.realtime.queueing = true; // subskrypcja przychodzi z delty REST
      final rid = await h.rooms.openDirectMessage(['inny']);
      final entry = await h.rooms.watchRoom(rid).first;
      expect(entry!.type, RoomType.direct);
      expect(entry.room, isNotNull);
    });
  });

  test('schemat: wersja i tabele', () async {
    h = Harness(executor: NativeDatabase.memory());
    await h.account.start();
    final version = await h.db.customSelect('PRAGMA user_version').getSingle();
    expect(version.read<int>('user_version'), RcDatabase.currentSchemaVersion);
    expect(h.db.schemaVersion, 4);
    final tables = await h.db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .map((row) => row.read<String>('name'))
        .get();
    expect(
      tables,
      containsAll([
        'rooms',
        'subscriptions',
        'messages',
        'tombstones',
        'room_sync_states',
        'sync_marks',
        'server_cache',
        'search_docs',
        'message_fts',
      ]),
    );
  });

  test(
    'miejsce na migracje: kroki po kolei, brak kroku przerywa otwarcie',
    () async {
      h = Harness();
      // Kilka instancji `RcDatabase` jest tu zamierzonych: osobne executory po kolei na jednym pliku.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('rc_data_migration');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/konto.sqlite');

      final v1 = RcDatabase(NativeDatabase(file));
      await v1.customSelect('SELECT 1').get();
      await v1.close();

      final missing = _NextVersionDatabase(NativeDatabase(file));
      await expectLater(
        missing.customSelect('SELECT 1').get(),
        throwsA(isA<StateError>()),
      );
      await missing.close();

      const next = RcDatabase.currentSchemaVersion + 1;
      final steps = <int>[];
      migrationSteps[next] = (m, db) async => steps.add(next);
      addTearDown(() => migrationSteps.remove(next));
      final upgraded = _NextVersionDatabase(NativeDatabase(file));
      final version = await upgraded
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), next);
      expect(steps, [next]);
      await upgraded.close();
    },
  );
}

class _NextVersionDatabase extends RcDatabase {
  _NextVersionDatabase(super.executor);

  @override
  int get schemaVersion => RcDatabase.currentSchemaVersion + 1;
}
