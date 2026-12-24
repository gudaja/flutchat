import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:rc_data/src/archive_auto.dart';
import 'package:rc_data/src/db/database.dart';
import 'package:rc_data/src/local_store.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Strony osi po 5, pobieranie archiwum po 4, bez przerw między żądaniami.
const config = SyncConfig(
  retryDelay: Duration(milliseconds: 5),
  roomWatchWait: Duration(milliseconds: 50),
  historyPageSize: 5,
  archivePageSize: 4,
  archiveRequestDelay: Duration.zero,
  archiveRateLimitWait: Duration(milliseconds: 20),
  backgroundSyncRequests: 1000,
  // Czas atrapy płynie w milisekundach: „doba” to 10 s zegara serwera.
  archiveFullCheckInterval: Duration(seconds: 10),
  removedRoomCheckDelay: Duration(milliseconds: 5),
);

const _inviter = UserRef(id: 'u9', username: 'zapraszajacy');

/// Automat archiwum (ARC-07): włączone zachowywanie samo pobiera wszystkie pokoje.
void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  MessageArchive archive() => h.account.archive;

  Future<ArchiveDownloadProgress> progress() => archive().watchDownload().first;

  Future<Set<String>> covered() async => (await progress()).rooms.keys.toSet();

  /// Pokój z [count] wiadomościami (więcej niż strona osi: pobieranie ma co robić).
  void room(
    String rid, {
    RoomType type = RoomType.channel,
    bool encrypted = false,
    int count = 7,
  }) {
    h.server.addRoom(rid, type: type, encrypted: encrypted);
    for (var i = 0; i < count; i++) {
      h.server.post(rid, '$rid $i');
    }
  }

  void invite(String rid) {
    room(rid);
    h.server.updateSubscription(
      rid,
      (s) => s.copyWith(status: SubscriptionStatus.invited, inviter: _inviter),
    );
  }

  Future<void> expectDownloaded(String rid) async => expect(
    await h.stored(rid),
    hasLength(h.server.roomMessages(rid).length),
    reason: rid,
  );

  test(
    'włączenie samo pobiera wszystkie rodzaje pokoi, bez zaproszeń',
    () async {
      h = Harness(config: config);
      room('kanal');
      room('grupa', type: RoomType.privateGroup);
      room('dm', type: RoomType.direct);
      room('dyskusja', type: RoomType.privateGroup);
      h.server.changeRoom('dyskusja', (r) => r.copyWith(parentRoomId: 'kanal'));
      room('zespol');
      h.server.changeRoom(
        'zespol',
        (r) => r.copyWith(teamId: 't1', teamMain: true),
      );
      room('kanal-zespolu');
      h.server.changeRoom('kanal-zespolu', (r) => r.copyWith(teamId: 't1'));
      room('szyfrowany', type: RoomType.privateGroup, encrypted: true);
      invite('zaproszenie');
      await h.connect();
      expect(await covered(), isEmpty);

      // Bez „Pobierz”: samo włączenie.
      await archive().setEnabled(enabled: true);
      await h.idle();
      const all = {
        'kanal',
        'grupa',
        'dm',
        'dyskusja',
        'zespol',
        'kanal-zespolu',
        'szyfrowany',
      };
      expect(await covered(), all);
      expect((await progress()).done, isTrue);
      for (final rid in all) {
        await expectDownloaded(rid);
      }
      expect(await h.stored('zaproszenie'), isEmpty);
      expect(h.server.count('history zaproszenie'), 0);
      for (final method in ['markRead', 'readThread', 'openRoom']) {
        expect(h.server.count(method), 0, reason: method);
      }
    },
  );

  test('nowe pokoje same dochodzą: dołączenie, rozmowa bezpośrednia, przyjęte '
      'zaproszenie, pokój dodany bez połączenia', () async {
    h = Harness(config: config);
    room('r1');
    invite('zaproszenie');
    await archive().setEnabled(enabled: true);
    await h.connect();
    expect(await covered(), {'r1'});

    room('dolaczony');
    final dm = await h.rooms.openDirectMessage(['ewa']);
    h.server.post(dm, 'cześć');
    await h.idle();
    expect(await covered(), {'r1', 'dolaczony', dm});
    await expectDownloaded('dolaczony');

    h.server.updateSubscription(
      'zaproszenie',
      (s) => s.copyWith(status: null, inviter: null),
    );
    await h.idle();
    expect(await covered(), contains('zaproszenie'));
    await expectDownloaded('zaproszenie');

    // Dodany przez kogoś (albo na innym urządzeniu), gdy nie było połączenia.
    h.realtime.disconnect();
    room('dodany');
    h.realtime.connect();
    await h.idle();
    expect(await covered(), contains('dodany'));
    await expectDownloaded('dodany');
  });

  test('pokój dodany i wiadomości wysłane przy wyłączonej aplikacji trafiają '
      'na urządzenie po starcie', () async {
    final dir = await Directory.systemTemp.createTemp('rc_data_auto');
    addTearDown(() => dir.delete(recursive: true));
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(
      () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
    );
    final file = File('${dir.path}/konto.sqlite');
    h = Harness(config: config, executor: NativeDatabase(file));
    room('r1');
    await archive().setEnabled(enabled: true);
    await h.connect();
    await expectDownloaded('r1');
    await h.account.stop();
    final server = h.server;
    expect(h.errors, isEmpty);
    await h.dispose();

    final late = server.post('r1', 'przy wyłączonej');
    final added = server.addRoom('nowy');
    server.post(added.id, 'w nowym');

    h = Harness(config: config, executor: NativeDatabase(file), server: server);
    // Chwila ostatniej pełnej rundy przeżywa restart.
    expect((await progress()).checkedAt, isNotNull);
    await h.connect();
    expect((await h.local(late.id))?.text, 'przy wyłączonej');
    await expectDownloaded('nowy');
  });

  test('opuszczony pokój przestaje być pobierany i uzgadniany, a jego historia '
      'zostaje na urządzeniu', () async {
    h = Harness(config: config);
    room('r1');
    room('r2');
    await archive().setEnabled(enabled: true);
    await h.connect();
    await expectDownloaded('r1');

    h.server.kick('r1');
    await h.idle();
    expect(await covered(), {'r2'});
    await expectDownloaded('r1');
    final calls = h.server.calls.where((c) => c.contains(' r1')).length;
    h.realtime.disconnect();
    h.realtime.connect();
    await h.idle();
    expect(h.server.calls.where((c) => c.contains(' r1')), hasLength(calls));
  });

  test('wyłączony pokój: pobrane zostają, wybór trwa po ponownym dołączeniu i '
      'po wyłączeniu i włączeniu całości', () async {
    h = Harness(config: config);
    room('r1');
    room('r2');
    await archive().setEnabled(enabled: true);
    await h.connect();
    await expectDownloaded('r1');
    final excluded = Recorder(archive().watchExcluded());
    addTearDown(excluded.cancel);

    await archive().setRoomExcluded('r1', excluded: true);
    await h.idle();
    expect(await covered(), {'r2'});
    await expectDownloaded('r1');
    expect(excluded.values.last, {'r1'});

    // Nie jest pobierany ani uzgadniany.
    int r1Calls() => h.server.calls.where((c) => c.contains(' r1')).length;
    final calls = r1Calls();
    h.realtime.disconnect();
    h.server.post('r1', 'po wyłączeniu');
    h.server.post('r2', 'po wyłączeniu');
    h.realtime.connect();
    await h.idle();
    expect(r1Calls(), calls);

    // Ponowne dołączenie.
    h.server.kick('r1');
    await h.idle();
    room('r1');
    await h.idle();
    expect(await covered(), {'r2'});

    // Wyłączenie i włączenie całości.
    await archive().setEnabled(enabled: false);
    expect(await covered(), isEmpty);
    await archive().setEnabled(enabled: true);
    await h.idle();
    expect(await covered(), {'r2'});
    expect(excluded.values.last, {'r1'});

    await archive().setRoomExcluded('r1', excluded: false);
    await h.idle();
    expect(await covered(), {'r1', 'r2'});
    await expectDownloaded('r1');
    expect(excluded.values.last, isEmpty);
  });

  test('wyłączenie całości przestaje pobierać i nie obejmuje nowych pokoi, '
      'pobrane zostają', () async {
    h = Harness(config: config);
    room('r1');
    await archive().setEnabled(enabled: true);
    await h.connect();
    await archive().setEnabled(enabled: false);
    await h.idle();
    expect(await covered(), isEmpty);
    await expectDownloaded('r1');
    room('r2');
    await h.idle();
    expect(await covered(), isEmpty);
    expect(h.server.count('history r2'), 0);
  });

  group('konta sprzed zmiany', () {
    test('włączone zachowywanie dostaje automat po aktualizacji', () async {
      h = Harness(config: config);
      room('r1');
      room('r2');
      // Baza poprzedniej wersji: ustawienie bez zleceń pobierania.
      await h.db
          .into(h.db.serverCache)
          .insert(
            ServerCacheCompanion.insert(
              kind: ArchiveKeys.kind,
              id: ArchiveKeys.enabled,
              value: 'true',
            ),
          );
      await h.connect();
      expect(await covered(), {'r1', 'r2'});
      await expectDownloaded('r2');
    });

    test(
      'pobieranie wybranych pokoi bez zachowywania zostaje przy wyborze',
      () async {
        h = Harness(config: config);
        room('r1');
        room('r2');
        await h.connect();
        await archive().download(rids: {'r1'});
        await h.idle();
        room('r3');
        await h.idle();
        expect(await covered(), {'r1'});
        expect(await h.stored('r2'), hasLength(lessThan(7)));
      },
    );
  });

  group('kolejność pobierania', () {
    test('najpierw termin utraty historii (z dokładnością do doby), potem '
        'ostatnia aktywność, na końcu pokoje bez terminu', () {
      final now = DateTime.utc(2026, 12);
      DateTime days(int d) => now.add(Duration(days: d));
      expect(
        downloadOrder([
          (rid: 'bez terminu, aktywny', deadline: null, activity: days(0)),
          (rid: 'bez terminu', deadline: null, activity: days(-50)),
          (rid: 'za 80 dni', deadline: days(80), activity: days(-10)),
          (rid: 'za 2 dni', deadline: days(2), activity: days(-88)),
          (
            rid: 'za 2 dni, aktywniejszy',
            deadline: days(2).add(const Duration(hours: 3)),
            activity: days(-87),
          ),
          (rid: 'teraz', deadline: now, activity: days(-1)),
        ]),
        [
          'teraz',
          'za 2 dni, aktywniejszy',
          'za 2 dni',
          'za 80 dni',
          'bez terminu, aktywny',
          'bez terminu',
        ],
      );
      const policy = RetentionPolicy(maxAge: Duration(days: 90));
      expect(lossDeadline(policy, days(-30), now), days(60));
      expect(lossDeadline(policy, days(-100), now), now);
      expect(lossDeadline(null, days(-30), now), isNull);
      expect(
        lossDeadline(
          const RetentionPolicy(maxAge: Duration(days: 9), filesOnly: true),
          days(-30),
          now,
        ),
        isNull,
      );
    });

    test(
      'pokój, któremu najbliżej do utraty historii, idzie pierwszy',
      () async {
        // Kanały: 90 dni; rozmowy bezpośrednie bez terminu.
        const day = Duration.millisecondsPerDay;
        h = Harness(
          config: config,
          settings: const {
            'RetentionPolicy_Enabled': true,
            'RetentionPolicy_AppliesToChannels': true,
            'RetentionPolicy_TTL_Channels': 90 * day,
          },
        );
        h.server.clock = DateTime.utc(2026).millisecondsSinceEpoch;
        // Ostatnia wiadomość sprzed 80 dni: za 10 dni serwer usunie całą historię.
        room('cichy');
        h.server.clock += 80 * day;
        room('dm', type: RoomType.direct);
        room('aktywny');
        await archive().setEnabled(enabled: true);
        await h.connect();
        final order = <String>[];
        for (final call in h.server.calls) {
          if (call.split(' ') case ['history', final rid, ...]
              when !order.contains(rid)) {
            order.add(rid);
          }
        }
        expect(order, ['cichy', 'aktywny', 'dm']);
      },
    );
  });

  group('uzgadnianie', () {
    Future<void> downloaded() async {
      h = Harness(config: config);
      for (final rid in ['r1', 'r2', 'r3']) {
        room(rid);
      }
      await archive().setEnabled(enabled: true);
      await h.connect();
    }

    Set<String> reconciled(int from) => {
      for (final call in h.server.calls.skip(from))
        if (call.split(' ') case ['updatedMessages', final rid, ...]) rid,
    };

    Future<Set<String>> round() async {
      final from = h.server.calls.length;
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      return reconciled(from);
    }

    test('runda pomija pokoje bez zmian, a nowa wiadomość, usunięcie i '
        'odpowiedź w wątku są uzgadniane', () async {
      await downloaded();
      expect(await round(), isEmpty);

      h.realtime.disconnect();
      final late = h.server.post('r1', 'w przerwie');
      final gone = h.server.roomMessages('r2').first;
      h.server.remove(gone.id);
      h.server.post(
        'r3',
        'odpowiedź',
        threadId: h.server.roomMessages('r3').first.id,
      );
      final from = h.server.calls.length;
      h.realtime.connect();
      await h.idle();
      expect(reconciled(from), {'r1', 'r2', 'r3'});
      expect((await h.local(late.id))?.text, 'w przerwie');
      expect(await h.local(gone.id), isNull);
      expect(await round(), isEmpty);
    });

    test('każdy pokój najpóźniej po dobie: edycja starszej wiadomości nie '
        'zmienia pokoju', () async {
      await downloaded();
      final old = h.server.roomMessages('r2').first;
      h.server.edit(old.id, 'poprawiona');
      expect(await round(), isEmpty);
      expect((await h.local(old.id))!.text, isNot('poprawiona'));

      h.server.clock += const Duration(seconds: 11).inMilliseconds;
      expect(await round(), {'r1', 'r2', 'r3'});
      expect((await h.local(old.id))!.text, 'poprawiona');
      expect(await round(), isEmpty);
    });

    test('pełne sprawdzenie rozłożone w czasie: część pokoi przed upływem '
        'doby, wszystkie najpóźniej po niej (ARC-08)', () async {
      h = Harness(config: config);
      final rids = [for (var i = 0; i < 12; i++) 'p$i'];
      for (final rid in rids) {
        room(rid, count: 2);
      }
      await archive().setEnabled(enabled: true);
      await h.connect();
      expect(await round(), isEmpty);

      // Trzy czwarte „doby” (10 s) od pobrania.
      h.server.clock += 7500;
      final early = await round();
      expect(early, isNotEmpty);
      expect(early.length, lessThan(rids.length));
      h.server.clock += 2600;
      final rest = await round();
      expect({...early, ...rest}, rids.toSet());
      expect(rest.intersection(early), isEmpty);
    });

    test('rozłożone pełne sprawdzenie nie jest częstsze niż raz na dobę '
        '(ARC-08)', () async {
      h = Harness(config: config);
      final rids = [for (var i = 0; i < 12; i++) 'p$i'];
      for (final rid in rids) {
        room(rid, count: 2);
      }
      await archive().setEnabled(enabled: true);
      await h.connect();
      expect(await round(), isEmpty);

      // Pięć „dób” (po 10 s) w rundach co dziesiątą część doby.
      final checks = {for (final rid in rids) rid: 0};
      for (var i = 0; i < 50; i++) {
        h.server.clock += 1000;
        for (final rid in await round()) {
          checks[rid] = checks[rid]! + 1;
        }
      }
      expect(checks.values.toSet(), {5});
    });

    test('runda po przerwie zaczyna od pokoju, któremu najbliżej do usunięcia '
        'wiadomości przez serwer (ARC-08)', () async {
      const day = Duration.millisecondsPerDay;
      h = Harness(
        config: config,
        settings: const {
          'RetentionPolicy_Enabled': true,
          'RetentionPolicy_AppliesToChannels': true,
          'RetentionPolicy_TTL_Channels': 90 * day,
        },
      );
      h.server.clock = DateTime.utc(2026).millisecondsSinceEpoch;
      room('b-stary');
      h.server.clock += 80 * day;
      room('a-nowy');
      await archive().setEnabled(enabled: true);
      await h.connect();

      h.realtime.disconnect();
      h.server.post('a-nowy', 'w przerwie');
      h.server.post('b-stary', 'w przerwie');
      final from = h.server.calls.length;
      h.realtime.connect();
      await h.idle();
      final order = [
        for (final call in h.server.calls.skip(from))
          if (call.split(' ') case ['updatedMessages', final rid, ...]) rid,
      ];
      expect(order.toSet(), {'a-nowy', 'b-stary'});
      expect(order.first, 'b-stary');
    });

    test('licznik pobranych wiadomości obejmuje pierwszą stronę pokoju '
        '(ARC-08)', () async {
      h = Harness(config: config);
      room('r1', count: 13);
      await archive().setEnabled(enabled: true);
      await h.connect();
      await expectDownloaded('r1');
      // Bez pierwszej strony (5) licznik nie sięgał liczby wiadomości pokoju.
      expect(
        (await progress()).rooms['r1']!.messages,
        greaterThanOrEqualTo(13),
      );
    });

    test('licznik pobranych liczy każdą wiadomość raz: strony na styku i '
        'odpowiedź pokazana też na kanale', () async {
      h = Harness(config: config);
      room('r1', count: 23);
      final parent = h.server.post('r1', 'wątek');
      h.server
        ..post('r1', 'odpowiedź', threadId: parent.id)
        ..post('r1', 'też na kanale', threadId: parent.id, showInChannel: true);
      await archive().setEnabled(enabled: true);
      await h.connect();
      await expectDownloaded('r1');
      expect(
        (await progress()).rooms['r1']!.messages,
        (await h.stored('r1')).length,
      );
    });

    test('stan „aktualna” z chwilą ostatniej pełnej rundy', () async {
      await downloaded();
      final first = (await progress()).checkedAt;
      expect(first, isNotNull);
      h.server.clock += 500;
      await round();
      final second = (await progress()).checkedAt!;
      expect(second.isAfter(first!), isTrue);
    });

    test('uzgadnianie nie czeka na koniec długiego pobierania', () async {
      await downloaded();
      // Długie pobieranie nowego pokoju i w tym czasie zmiana w pobranym.
      h.realtime.disconnect();
      room('duzy', count: 60);
      final late = h.server.post('r1', 'w przerwie');
      var historyAfterReconcile = 0;
      var reconciled = false;
      h.server.during = (method) {
        if (method == 'updatedMessages') reconciled = true;
        if (method == 'history' && reconciled) historyAfterReconcile++;
      };
      h.realtime.connect();
      await h.idle();
      expect((await h.local(late.id))?.text, 'w przerwie');
      expect(historyAfterReconcile, greaterThan(0));
    });
  });
}
