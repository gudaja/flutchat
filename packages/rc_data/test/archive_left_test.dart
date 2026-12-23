// ARC-09: historia opuszczonego pokoju zostaje na urządzeniu, dopóki użytkownik jej nie usunie.

import 'dart:convert';

import 'package:drift/drift.dart' show Variable;
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart' show SyncConfig;
import 'package:rc_data/src/local_store.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

const config = SyncConfig(
  retryDelay: Duration(milliseconds: 5),
  roomWatchWait: Duration(milliseconds: 50),
  historyPageSize: 5,
  archivePageSize: 4,
  archiveRequestDelay: Duration.zero,
  archiveRateLimitWait: Duration(milliseconds: 20),
  backgroundSyncRequests: 1000,
  removedRoomCheckDelay: Duration(milliseconds: 5),
);

void main() {
  late Harness h;
  late FakeCipher cipher;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  Harness harness({bool e2ee = false}) => h = Harness(
    config: config,
    e2ee: e2ee ? (server) => cipher = FakeCipher(server) : null,
  );

  MessageArchive archive() => h.account.archive;

  Future<List<LeftRoom>> left() => archive().watchLeftRooms().first;

  Future<Set<String>> listed() async => {
    for (final entry in await h.rooms.watchRooms(includeHidden: true).first)
      entry.rid,
  };

  int callsAbout(String rid) =>
      h.server.calls.where((c) => c.contains(rid)).length;

  /// Pokój z wiadomościami i wątkiem (3 odpowiedzi).
  Future<String> room(String rid, {int count = 7}) async {
    h.server.addRoom(rid, type: RoomType.privateGroup, name: 'Nazwa $rid');
    for (var i = 0; i < count; i++) {
      h.server.post(rid, '$rid $i');
    }
    final parent = h.server.post(rid, '$rid wątek');
    for (var i = 0; i < 3; i++) {
      h.server.post(rid, '$rid odpowiedź $i', threadId: parent.id);
    }
    return parent.id;
  }

  Future<void> start() async {
    await archive().setEnabled(enabled: true);
    await h.connect();
  }

  Future<int> docs(String rid) async =>
      (await h.db
              .customSelect(
                'SELECT count(*) AS n FROM search_docs WHERE rid = ?',
                variables: [Variable(rid)],
              )
              .getSingle())
          .read<int>('n');

  group('opuszczenie przy włączonym zachowywaniu', () {
    test(
      'wyjście: wiadomości, wątki i dane pokoju zostają, pokój znika z listy '
      'i nie dostaje żądań',
      () async {
        harness();
        final thread = await room('r1');
        await room('r2');
        await start();
        final server = h.server.roomMessages('r1').length;
        expect(await h.stored('r1'), hasLength(server));

        await h.account.roomOperations.leave('r1');
        await h.idle();

        expect(await listed(), {'r2'});
        final stored = await h.stored('r1');
        expect(stored, hasLength(server));
        expect(stored.every((m) => m.archivedAt != null), isTrue);
        expect(await docs('r1'), greaterThan(0));
        final rooms = await left();
        expect(rooms, hasLength(1));
        expect(rooms.single.rid, 'r1');
        expect(rooms.single.entry.title(useRealName: false), 'Nazwa r1');
        expect(rooms.single.entry.type, RoomType.privateGroup);
        expect(rooms.single.messages, server);
        expect((await archive().watchDownload().first).rooms.keys, ['r2']);

        // Oś i wątek tylko z bazy, bez żądań (także po ponownym połączeniu).
        final calls = callsAbout('r1');
        final page = await h.timeline('r1');
        expect(page, isNotEmpty);
        while (await h.messages.loadOlder('r1')) {}
        expect(
          (await h.timeline('r1')).length,
          server - 3, // bez odpowiedzi w wątku
        );
        await h.threads.openThread('r1', thread);
        expect(await h.replyTexts('r1', thread), [
          'r1 odpowiedź 0',
          'r1 odpowiedź 1',
          'r1 odpowiedź 2',
        ]);
        await h.threads.closeThread('r1', thread);
        final window = await h.operations.openWindow(
          'r1',
          stored.firstWhere((m) => m.text == 'r1 0').id,
        );
        await window.close();
        await h.messages.openRoom('r1');
        await h.messages.closeRoom('r1');
        h.realtime.disconnect();
        h.realtime.connect();
        await h.idle();
        expect(callsAbout('r1'), calls);
        expect(await h.stored('r1'), hasLength(server));
      },
    );

    test('usunięcie przez kogoś, także przy wyłączonej aplikacji', () async {
      harness();
      await room('r1');
      await room('r2');
      await start();
      h.server.kick('r1');
      await h.idle();
      expect([for (final r in await left()) r.rid], ['r1']);

      // Przy wyłączonej aplikacji: lista pokoi po starcie.
      await h.account.stop();
      h.realtime.disconnect();
      h.server.kick('r2');
      await h.connect();
      expect({for (final r in await left()) r.rid}, {'r1', 'r2'});
      expect(await h.stored('r2'), isNotEmpty);
    });

    test('bez zachowywania i dla zaproszeń historia znika jak dotąd', () async {
      harness();
      await room('r1');
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      expect(await h.stored('r1'), isNotEmpty);
      h.server.kick('r1');
      await h.idle();
      expect(await h.stored('r1'), isEmpty);
      expect(await left(), isEmpty);

      await archive().setEnabled(enabled: true);
      h.server.addRoom('zap');
      h.server.updateSubscription(
        'zap',
        (s) => s.copyWith(
          status: SubscriptionStatus.invited,
          inviter: const UserRef(id: 'u9', username: 'ktos'),
        ),
      );
      await h.idle();
      h.server.kick('zap');
      await h.idle();
      expect(await left(), isEmpty);
    });

    test(
      'pokój wyłączony z historii też zostaje: pobrane wiadomości zostają',
      () async {
        harness();
        await room('r1');
        await start();
        await archive().setRoomExcluded('r1', excluded: true);
        h.server.kick('r1');
        await h.idle();
        expect([for (final r in await left()) r.rid], ['r1']);
        expect(await h.stored('r1'), isNotEmpty);
      },
    );

    test(
      'pokój szyfrowany: odszyfrowana treść zostaje, nieodszyfrowana i klucz '
      'znikają',
      () async {
        harness(e2ee: true);
        h.server
          ..addRoom('s1', type: RoomType.privateGroup, encrypted: true)
          ..updateSubscription(
            's1',
            (s) => s.copyWith(
              e2eKey: 'klucz-pokoju',
              e2eSuggestedKey: 'klucz-proponowany',
              oldRoomKeys: [
                {'e2eKeyId': 'k0', 'E2EKey': 'stary-klucz'},
              ],
              suggestedOldRoomKeys: [
                {'e2eKeyId': 'k0', 'E2EKey': 'stary-proponowany'},
              ],
            ),
          );
        cipher.keys['s1'] = 'k1';
        final readable = h.server.postEncrypted(
          's1',
          fakeEncrypt('k1', {'msg': 'tajne'}),
        );
        final unreadable = h.server.postEncrypted(
          's1',
          fakeEncrypt('k2', {'msg': 'inny klucz'}),
        );
        await start();
        await h.account.whenDecrypted();
        await h.idle();
        expect((await h.local(unreadable.id))?.e2e?.retryable, isTrue);
        expect(cipher.subscriptions, contains('s1'));

        h.server.kick('s1');
        await h.idle();
        expect((await h.local(readable.id))?.text, 'tajne');
        expect(await h.local(unreadable.id), isNull);
        expect(cipher.subscriptions, isNot(contains('s1')));
        expect(cipher.rooms, isNot(contains('s1')));
        // Zaszyfrowane klucze pokoju z subskrypcji nie zostają we wpisie ani w eksporcie.
        final entry = await (h.db.select(
          h.db.serverCache,
        )..where((r) => r.id.equals(ArchiveKeys.left('s1')))).getSingle();
        final exported = jsonEncode([
          await for (final batch in archive().exportBatches()) batch.toJson(),
        ]);
        for (final text in [entry.value, exported]) {
          expect(text, isNot(contains('klucz')));
          expect(text, isNot(contains('"E2EKey"')));
        }
        expect(
          [for (final r in await left()) r.entry.subscription.e2eKey],
          [null],
        );
      },
    );
  });

  group('skasowanie pokoju', () {
    test('zdarzenie usunięcia pokoju i lista pokoi usuwają historię', () async {
      harness();
      await room('r1');
      await room('r2');
      await room('r3');
      await start();

      // Z samym usunięciem subskrypcji, jak serwer 9.1.2: rozstrzyga lista pokoi.
      h.server.deleteRoom('r1', roomEvent: false);
      await h.idle();
      expect(await h.stored('r1'), isEmpty);
      expect(await docs('r1'), 0);
      h.server.deleteRoom('r2');
      await h.idle();
      expect(await h.stored('r2'), isEmpty);
      expect(await left(), isEmpty);

      // Opuszczony wcześniej, skasowany przy wyłączonej aplikacji.
      h.server.kick('r3');
      await h.idle();
      expect([for (final r in await left()) r.rid], ['r3']);
      await h.account.stop();
      h.realtime.disconnect();
      h.server.deleteRoom('r3', roomEvent: false);
      await h.connect();
      expect(await left(), isEmpty);
      expect(await h.stored('r3'), isEmpty);
    });
  });

  group('powrót', () {
    test(
      'scala historię: bez duplikatów, nowe i zmienione wiadomości, usunięte '
      'ręcznie znikają, automat rusza dalej',
      () async {
        harness();
        await room('r1', count: 12);
        await start();
        final before = await h.stored('r1');
        h.server.kick('r1');
        await h.idle();

        // W czasie nieobecności.
        final gone = before.firstWhere((m) => m.text == 'r1 3');
        h.server.remove(gone.id);
        final edited = before.firstWhere((m) => m.text == 'r1 5');
        h.server.edit(edited.id, 'r1 5 zmieniona');
        h.server.post('r1', 'r1 w czasie nieobecności');

        await h.account.roomOperations.join('r1');
        await h.idle();
        expect(await left(), isEmpty);
        final stored = await h.stored('r1');
        final server = h.server.roomMessages('r1');
        expect(
          stored.map((m) => m.id).toSet(),
          server.map((m) => m.id).toSet(),
        );
        expect(stored, hasLength(server.length));
        expect(stored.every((m) => m.archivedAt == null), isTrue);
        expect(
          stored.firstWhere((m) => m.id == edited.id).text,
          'r1 5 zmieniona',
        );
        final progress = await archive().watchDownload().first;
        expect(progress.rooms['r1']?.phase, ArchiveDownloadPhase.done);

        // Dalej uzgadniany jak każdy pokój.
        h.realtime.disconnect();
        final later = h.server.post('r1', 'po powrocie');
        h.realtime.connect();
        await h.idle();
        expect(await h.local(later.id), isNotNull);
      },
    );
  });

  group('usunięcie historii', () {
    test(
      '„Usuń historię”: wiadomości, indeks i kosz znikają i nie wracają',
      () async {
        harness();
        await room('r1');
        await room('r2');
        await start();
        h.server.remove(h.server.roomMessages('r1').first.id);
        await h.idle();
        h.server.kick('r1');
        await h.idle();

        // Kopie plików: zostają po wyjściu, znikają dopiero po usunięciu historii.
        final ids = {for (final m in h.server.roomMessages('r1')) m.id};
        final other = {for (final m in h.server.roomMessages('r2')) m.id};
        expect(ids, isNotEmpty);
        expect(await archive().missingMessages({...ids, ...other}), isEmpty);

        await archive().deleteLeftRoom('r1');
        await h.idle();
        expect(await left(), isEmpty);
        expect(await h.stored('r1'), isEmpty);
        expect(await docs('r1'), 0);
        final tombstones = await (h.db.select(
          h.db.tombstones,
        )..where((t) => t.rid.equals('r1'))).get();
        expect(tombstones, isEmpty);
        expect(await archive().missingMessages({...ids, ...other}), ids);

        h.realtime.disconnect();
        h.realtime.connect();
        await h.idle();
        expect(await h.stored('r1'), isEmpty);
        expect(await left(), isEmpty);

        // Pokoju, do którego należę, ta metoda nie rusza.
        await archive().deleteLeftRoom('r2');
        expect(await h.stored('r2'), isNotEmpty);
      },
    );

    test(
      'wyjście z „Usuń też historię”, przed odpowiedzią i po niej',
      () async {
        harness();
        await room('r1');
        await room('r2');
        await start();
        await h.account.roomOperations.leave('r1', forgetHistory: true);
        await h.idle();
        expect(await h.stored('r1'), isEmpty);
        expect(await left(), isEmpty);

        // Zdarzenie usunięcia subskrypcji dociera dopiero po odpowiedzi.
        h.realtime.queueing = true;
        await h.account.roomOperations.leave('r2', forgetHistory: true);
        h.realtime
          ..queueing = false
          ..flush();
        await h.idle();
        expect(await h.stored('r2'), isEmpty);
        expect(await left(), isEmpty);
      },
    );

    test('usunięcie zachowanych obejmuje opuszczone pokoje', () async {
      harness();
      await room('r1');
      await room('r2');
      await start();
      h.server.kick('r1');
      await h.idle();
      final usage = await archive().usage();
      expect(usage.archived, (await h.stored('r1')).length);

      await archive().clearArchived();
      expect(await left(), isEmpty);
      expect(await h.stored('r1'), isEmpty);
      expect(await h.stored('r2'), isNotEmpty);
    });
  });

  test('pliki opuszczonego pokoju nie są kopiowane od nowa', () async {
    harness();
    h.server.addRoom('r1');
    final m = h.server.post('r1', 'z plikiem');
    h.server.messages[m.id] = m.copyWith(
      attachments: const [
        Attachment(type: 'file', title: 'a.pdf', titleLink: '/f'),
      ],
    );
    await start();
    expect((await archive().messagesWithFiles()).messages, hasLength(1));
    h.server.kick('r1');
    await h.idle();
    expect((await archive().messagesWithFiles()).messages, isEmpty);
  });

  test('eksport i przywrócenie obejmują opuszczone pokoje', () async {
    harness();
    await room('r1');
    await room('r2');
    await start();
    h.server.kick('r1');
    await h.idle();
    final batches = [
      await for (final batch in archive().exportBatches())
        ArchiveBatch.fromJson(
          jsonDecode(jsonEncode(batch.toJson())) as Map<String, Object?>,
        ),
    ];
    final count = (await h.stored('r1')).length;
    await h.dispose();

    // Czyste urządzenie bez pokoju r1.
    final server = FakeServer()..addRoom('r2');
    h = Harness(config: config, server: server);
    await h.connect();
    for (final batch in batches) {
      await archive().restoreBatch(batch);
    }
    await h.idle();
    final rooms = await left();
    expect([for (final r in rooms) r.rid], ['r1']);
    expect(rooms.single.messages, count);
    expect(rooms.single.entry.title(useRealName: false), 'Nazwa r1');
    await h.dispose();

    // Urządzenie, które do pokoju należy: wiadomości zwykłe, bez wpisu.
    final joined = FakeServer()..addRoom('r1');
    h = Harness(config: config, server: joined);
    await h.connect();
    for (final batch in batches) {
      await archive().restoreBatch(batch);
    }
    await h.idle();
    expect(await left(), isEmpty);
    final restored = await h.stored('r1');
    expect(restored, isNotEmpty);
    expect(restored.where((m) => m.archivedAt != null), isEmpty);
  });

  test('wylogowanie usuwa historię opuszczonych pokoi', () async {
    harness();
    await room('r1');
    await start();
    h.server.kick('r1');
    await h.idle();
    expect(await left(), hasLength(1));
    await h.account.wipe();
    final rows = await (h.db.select(
      h.db.serverCache,
    )..where((r) => r.id.equals(ArchiveKeys.left('r1')))).get();
    expect(rows, isEmpty);
    expect(await h.stored('r1'), isEmpty);
  });
}
