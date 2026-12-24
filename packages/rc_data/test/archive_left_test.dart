// ARC-09: historia opuszczonego pokoju zostaje na urządzeniu, dopóki użytkownik jej nie usunie.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart'
    show
        ApplyInterceptor,
        QueryExecutor,
        QueryInterceptor,
        Value,
        Variable,
        driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart' show SyncConfig;
import 'package:rc_data/src/archive.dart' show SyncedMessageArchive;
import 'package:rc_data/src/db/database.dart' show MessagesCompanion;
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
  archiveCountDelay: Duration(milliseconds: 5),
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
        expect(await archive().lockedFileMessages({readable.id}), isEmpty);

        h.server.kick('s1');
        await h.idle();
        expect((await h.local(readable.id))?.text, 'tajne');
        // Bez klucza pokoju inne urządzenie nie otworzy kopii jego plików.
        expect(await archive().lockedFileMessages({readable.id}), {
          readable.id,
        });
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

  group('skasowanie po przerwie dłuższej niż kosz serwera', () {
    test('rooms.info rozstrzyga: brak pokoju usuwa historię, brak dostępu i '
        'istniejący kanał ją zostawiają', () async {
      harness();
      await room('r1');
      await room('r2');
      h.server.addRoom('c1', name: 'kanał');
      h.server.post('c1', 'c1 0');
      await start();
      for (final rid in ['r1', 'r2', 'c1']) {
        h.server.kick(rid);
      }
      await h.idle();
      expect(await left(), hasLength(3));

      // Krótka przerwa: bez sprawdzania pokoi.
      h.realtime.disconnect();
      h.server.clock += const Duration(days: 2).inMilliseconds;
      h.realtime.connect();
      await h.idle();
      expect(h.server.count('room'), 0);

      // Skasowanie w czasie przerwy, po której kosz serwera już go nie pamięta.
      await h.account.stop();
      h.realtime.disconnect();
      h.server.deleteRoom('r1', roomEvent: false);
      h.server.removedRooms.clear();
      h.server.clock += const Duration(days: 31).inMilliseconds;
      h.server.during = (method) {
        if (h.server.calls.last == 'room r2') {
          throw const RcForbiddenException('brak dostępu');
        }
      };
      await h.connect();
      h.server.during = null;
      expect({for (final r in await left()) r.rid}, {'r2', 'c1'});
      expect(await h.stored('r1'), isEmpty);
      expect(await h.stored('r2'), isNotEmpty);
      expect(h.server.count('room'), 3);

      // Następne połączenie po krótkiej przerwie znów bez sprawdzania.
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      expect(h.server.count('room'), 3);
    });
  });

  group('wątek bez wiadomości początkowej w bazie', () {
    test('opuszczony pokój: bez żądań, odpowiedzi z bazy bez wiadomości początkowej', () async {
      harness();
      final thread = await room('r1');
      await start();
      h.server.kick('r1');
      await h.idle();
      await (h.db.delete(
        h.db.messages,
      )..where((m) => m.id.equals(thread))).go();
      final calls = h.server.calls.length;
      await h.threads.openThread('r1', thread);
      await h.idle();
      expect(h.server.calls.length, calls);
      final snapshot = await h.thread('r1', thread);
      expect(snapshot.parent, isNull);
      expect(snapshot.loaded, isTrue);
      expect(snapshot.hasOlder, isFalse);
      expect(
        [for (final m in snapshot.replies) m.text],
        ['r1 odpowiedź 0', 'r1 odpowiedź 1', 'r1 odpowiedź 2'],
      );
      expect(await h.threads.loadOlderReplies('r1', thread), isFalse);
      expect(h.server.calls.length, calls);
      await h.threads.closeThread('r1', thread);
    });

    test('pokój dołączony, wątek tylko w archiwum: jedno pytanie o wiadomość '
        'początkową, bez listy odpowiedzi, której serwer by odmówił', () async {
      harness();
      final thread = await room('r1');
      await start();
      // Jak po czyszczeniu przez politykę przechowywania (bez zdarzeń): archiwum zachowało
      // odpowiedzi, a wiadomości początkowej nie ma ani na serwerze, ani w bazie.
      final replies = [for (final m in h.server.threadReplies(thread)) m.id];
      h.server.messages
        ..remove(thread)
        ..removeWhere((id, _) => replies.contains(id));
      await (h.db.update(h.db.messages)..where((m) => m.id.isIn(replies)))
          .write(const MessagesCompanion(archivedAt: Value(1)));
      await (h.db.delete(
        h.db.messages,
      )..where((m) => m.id.equals(thread))).go();
      final before = h.server.calls.length;
      await h.threads.openThread('r1', thread);
      await h.idle();
      final snapshot = await h.thread('r1', thread);
      expect(snapshot.parent, isNull);
      expect(snapshot.loaded, isTrue);
      expect(snapshot.replies, hasLength(3));
      expect(snapshot.replies.every((m) => m.archivedAt != null), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await h.idle();
      expect(h.server.calls.skip(before).where((c) => c.contains(thread)), [
        'message $thread',
      ]);
      await h.threads.closeThread('r1', thread);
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

  group('powrót w dowolnej kolejności zdarzeń', () {
    test('zapominanie wątków bez okna zaraz po zdjęciu wpisu nie usuwa odpowiedzi', () async {
      harness();
      final thread = await room('r1');
      await start();
      h.server.kick('r1');
      await h.idle();
      await h.account.stop();
      // Kolejność z wyścigu: subskrypcja wraca, archiwum zdejmuje wpis, a zaraz potem
      // otwarcie pokoju pobiera najnowszą stronę i zapomina wątki bez okna. Zlecenie
      // powstaje w tym samym kroku co zdjęcie wpisu, więc nie ma chwili bez ochrony.
      final store = LocalStore(h.db);
      await store.upsertSubscription(
        const Subscription(
          id: 's-r1',
          rid: 'r1',
          type: RoomType.privateGroup,
          name: 'Nazwa r1',
        ),
      );
      final count = (await h.stored('r1')).length;
      expect(await store.takeRejoined('r1', job: (_) => '{}'), isNotNull);
      await store.forgetWindowlessReplies('r1');
      expect([
        for (final m in await h.stored('r1'))
          if (m.threadId == thread) m.text,
      ], hasLength(3));
      // Zdarzenie usunięcia zbiorczego w nieotwartym pokoju w tej samej chwili.
      await store.resetRoomMessages('r1');
      expect(await h.stored('r1'), hasLength(count));
    });

    test(
      'powrót między sprawdzeniem zlecenia a usunięciem nie usuwa odpowiedzi',
      () async {
        final between = _Between();
        h = Harness(
          config: config,
          executor: NativeDatabase.memory().interceptWith(between),
        );
        final thread = await room('r1');
        await start();
        h.server.kick('r1');
        await h.idle();
        await h.account.stop();
        final store = LocalStore(h.db);
        await store.upsertSubscription(
          const Subscription(
            id: 's-r1',
            rid: 'r1',
            type: RoomType.privateGroup,
            name: 'Nazwa r1',
          ),
        );
        Future<void> takeRejoined() async =>
            store.takeRejoined('r1', job: (_) => '{}');

        // Archiwum zdejmuje wpis zaraz po tym, jak zapominanie sprawdziło, że pokój nie ma
        // zlecenia, a zanim cokolwiek usunęło.
        between.after(ArchiveKeys.job('r1'), takeRejoined);
        await store.forgetWindowlessReplies('r1');
        await between.done;
        expect(await store.isLeftRoom('r1'), isFalse);
        expect([
          for (final m in await h.stored('r1'))
            if (m.threadId == thread) m.text,
        ], hasLength(3));
      },
    );

    test('powrót między sprawdzeniem zlecenia a pobraniem pokoju od nowa nie usuwa '
        'historii', () async {
      final between = _Between();
      h = Harness(
        config: config,
        executor: NativeDatabase.memory().interceptWith(between),
      );
      await room('r1');
      await start();
      h.server.kick('r1');
      await h.idle();
      await h.account.stop();
      final store = LocalStore(h.db);
      await store.upsertSubscription(
        const Subscription(
          id: 's-r1',
          rid: 'r1',
          type: RoomType.privateGroup,
          name: 'Nazwa r1',
        ),
      );
      final count = (await h.stored('r1')).length;
      between.after(
        ArchiveKeys.job('r1'),
        () async => store.takeRejoined('r1', job: (_) => '{}'),
      );
      await store.resetRoomMessages('r1');
      await between.done;
      expect(await store.isLeftRoom('r1'), isFalse);
      expect(await h.stored('r1'), hasLength(count));
    });

    test('pokój wyłączony z zachowywania: po powrocie odpowiedzi w wątkach zostają, '
        'a usunięte ręcznie w czasie nieobecności znikają', () async {
      harness();
      final thread = await room('r1');
      await start();
      await archive().setRoomExcluded('r1', excluded: true);
      h.server.kick('r1');
      await h.idle();
      final gone = h.server
          .roomMessages('r1')
          .firstWhere((m) => m.text == 'r1 odpowiedź 1');
      h.server.remove(gone.id);

      await h.account.roomOperations.join('r1');
      await h.idle();
      await h.messages.openRoom('r1');
      await h.idle();
      expect(await left(), isEmpty);
      expect([
        for (final m in await h.stored('r1'))
          if (m.threadId == thread) m.text,
      ], unorderedEquals(['r1 odpowiedź 0', 'r1 odpowiedź 2']));
      expect((await h.stored('r1')).every((m) => m.archivedAt == null), isTrue);
      // Dalej wyłączony: bez zlecenia i bez postępu.
      expect((await archive().watchDownload().first).rooms, isEmpty);
      expect(await archive().watchExcluded().first, {'r1'});
      await h.messages.closeRoom('r1');
      await h.idle();
      final calls = callsAbout('r1');
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      expect(callsAbout('r1'), calls);
    });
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

    // Urządzenie, które do r1 należy: wiadomości zwykłe, bez wpisu. Do r2 (dołączonego
    // w pliku) tu nie należy, więc trafia do opuszczonych.
    final joined = FakeServer()..addRoom('r1');
    h = Harness(config: config, server: joined);
    await h.connect();
    for (final batch in batches) {
      await archive().restoreBatch(batch);
    }
    await h.idle();
    expect([for (final r in await left()) r.rid], ['r2']);
    final restored = await h.stored('r1');
    expect(restored, isNotEmpty);
    expect(restored.where((m) => m.archivedAt != null), isEmpty);
  });

  group('przywrócenie pokoju w innym stanie niż w pliku', () {
    /// Eksport konta z dołączonymi pokojami r1 (wątek) i r2.
    Future<List<ArchiveBatch>> exported() async {
      harness();
      await room('r1');
      await room('r2');
      await start();
      final batches = [
        await for (final batch in archive().exportBatches())
          ArchiveBatch.fromJson(
            jsonDecode(jsonEncode(batch.toJson())) as Map<String, Object?>,
          ),
      ];
      await h.dispose();
      return batches;
    }

    Future<void> restore(
      List<ArchiveBatch> batches, {
      DateTime? exportedAt,
    }) async {
      archive().beginRestore(exportedAt: exportedAt);
      for (final batch in batches) {
        await archive().restoreBatch(batch);
      }
      await h.idle();
    }

    Future<int> roomRows(String rid) async => (await (h.db.select(
      h.db.rooms,
    )..where((r) => r.id.equals(rid))).get()).length;

    test('pokój nieznany tutaj trafia do opuszczonych z chwilą zapisu pliku i daje '
        'się usunąć', () async {
      final batches = await exported();
      final count = [
        for (final b in batches)
          for (final m in b.messages)
            if (m['rid'] == 'r1') m,
      ].length;
      final at = DateTime.utc(2026, 12, 20, 10);
      h = Harness(config: config, server: FakeServer()..addRoom('r2'));
      await h.connect();
      await restore(batches, exportedAt: at);

      final rooms = await left();
      expect([for (final r in rooms) r.rid], ['r1']);
      expect(rooms.single.fromFile, isTrue);
      expect(rooms.single.leftAt, at);
      expect(rooms.single.messages, count);
      expect(rooms.single.entry.title(useRealName: false), 'Nazwa r1');
      expect(rooms.single.entry.type, RoomType.privateGroup);
      expect(
        (await h.stored('r1'))
            .every((m) => m.archivedAt?.isAtSameMomentAs(at) ?? false),
        isTrue,
      );
      expect(await roomRows('r1'), 0);
      expect(
        (await archive().watchDownload().first).rooms.keys,
        isNot(contains('r1')),
      );
      // Bez żądań do pokoju, którego konto nie ma.
      expect(callsAbout('r1'), 0);

      await archive().deleteLeftRoom('r1');
      expect(await left(), isEmpty);
      expect(await h.stored('r1'), isEmpty);
    });

    test('przywrócenie przed listą pokoi z serwera: pokój, do którego konto należy, '
        'wraca uzgodniony od znaczników z pliku', () async {
      final batches = await exported();
      final server = h.server;
      final gone = server
          .roomMessages('r1')
          .firstWhere((m) => m.text == 'r1 2');
      // Usunięta po zapisie pliku, a przed przywróceniem.
      server.remove(gone.id);
      h = Harness(config: config, server: server);
      // Bez sieci: lista pokoi jeszcze nieznana.
      await h.account.start();
      await restore(batches);

      h.realtime.connect();
      await h.idle();
      expect(await left(), isEmpty);
      expect(await h.local(gone.id), isNull);
      expect(
        {for (final m in await h.stored('r1')) m.id},
        {for (final m in server.roomMessages('r1')) m.id},
      );
      expect((await h.stored('r1')).every((m) => m.archivedAt == null), isTrue);
    });

    test(
      'pokój opuszczony tutaj: wiadomości z pliku dochodzą do jego historii z '
      'tutejszą datą',
      () async {
        final batches = await exported();
        final server = FakeServer()..addRoom('r2');
        h = Harness(config: config, server: server);
        server.addRoom('r1', type: RoomType.privateGroup, name: 'Nazwa r1');
        server.post('r1', 'tutaj przed wyjściem');
        await start();
        server.kick('r1');
        await h.idle();
        final here = (await left()).single;
        expect(here.fromFile, isFalse);

        await restore(batches, exportedAt: DateTime.utc(2026, 12, 20));
        final rooms = await left();
        expect([for (final r in rooms) r.rid], ['r1']);
        expect(rooms.single.leftAt, here.leftAt);
        expect(rooms.single.fromFile, isFalse);
        expect(rooms.single.messages, greaterThan(here.messages));
        expect(
          (await h.stored(
            'r1',
          )).every((m) => m.archivedAt?.isAtSameMomentAs(here.leftAt) ?? false),
          isTrue,
        );
        expect(await roomRows('r1'), 0);
      },
    );

    test('opuszczony w pliku i tutaj: data tutejsza; nowy plik nie dziedziczy '
        'zamian z poprzedniego', () async {
      harness();
      await room('r1');
      await start();
      h.server.kick('r1');
      await h.idle();
      final file = [
        await for (final batch in archive().exportBatches())
          ArchiveBatch.fromJson(
            jsonDecode(jsonEncode(batch.toJson())) as Map<String, Object?>,
          ),
      ];
      final fileAt = (await left()).single.leftAt;
      await h.dispose();

      // Tu pokój też opuszczony, w innej chwili.
      final server = FakeServer();
      h = Harness(config: config, server: server);
      server
        ..clock += 5000
        ..addRoom('r1', type: RoomType.privateGroup, name: 'Nazwa r1')
        ..post('r1', 'tutaj');
      await start();
      server.kick('r1');
      await h.idle();
      final here = (await left()).single.leftAt;
      expect(here, isNot(fileAt));
      await restore(file);
      expect(
        (await h.stored('r1'))
            .every((m) => m.archivedAt?.isAtSameMomentAs(here) ?? false),
        isTrue,
      );

      // Kolejny plik: same wiadomości r1 zachowane przez serwer z tą samą chwilą co
      // poprzedni wpis opuszczenia. Bez wpisu w tym pliku zostają, jak są w nim.
      final messages = [
        for (final b in file)
          for (final m in b.messages)
            {
              ...m,
              'id': 'x${m['id']}',
              'json': (m['json']! as String).replaceAll(
                '"_id":"${m['id']}"',
                '"_id":"x${m['id']}"',
              ),
            },
      ];
      await restore([ArchiveBatch(messages: messages)]);
      final copies = [
        for (final m in await h.stored('r1'))
          if (m.id.startsWith('x')) m,
      ];
      expect(copies, isNotEmpty);
      expect(
        copies.every((m) => m.archivedAt?.isAtSameMomentAs(fileAt) ?? false),
        isTrue,
      );
    });
  });

  group('ARC-12', () {
    Future<int> counter(String rid) async =>
        (await archive().watchDownload().first).rooms[rid]!.messages;

    /// Licznik pobranych liczy pokój ze zmianami po krótkiej chwili.
    Future<void> counted() async {
      await h.idle();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await h.idle();
    }

    test('licznik pobranych po powrocie do pokoju i po uzgodnieniu to liczba '
        'wiadomości w bazie', () async {
      harness();
      await room('r1', count: 10);
      await start();
      h.server.kick('r1');
      await h.idle();
      h.server.post('r1', 'w czasie nieobecności');
      final gone = h.server.roomMessages('r1').first;
      h.server.remove(gone.id);

      await h.account.roomOperations.join('r1');
      await counted();
      expect(await counter('r1'), (await h.stored('r1')).length);

      // Uzgodnienie po połączeniu dopisuje wiadomość z przerwy.
      h.realtime.disconnect();
      final late = h.server.post('r1', 'w przerwie');
      h.realtime.connect();
      await counted();
      expect(await h.local(late.id), isNotNull);
      expect(await counter('r1'), (await h.stored('r1')).length);
    });

    test('zatrzymanie archiwum w trakcie powrotu do pokoju: ochrona historii '
        'nie znika bez zlecenia', () async {
      final dir = await Directory.systemTemp.createTemp('rc_data_left');
      addTearDown(() => dir.delete(recursive: true));
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final file = File('${dir.path}/konto.sqlite');
      final rejoin = _OnRejoin();
      h = Harness(
        config: config,
        executor: NativeDatabase(file).interceptWith(rejoin),
      );
      final thread = await room('r1');
      await start();
      h.server.kick('r1');
      await h.idle();
      final count = (await h.stored('r1')).length;
      // Archiwum staje zaraz po odczycie pokoi, do których konto wróciło.
      rejoin.action = (h.account.archive as SyncedMessageArchive).stop;
      await h.account.roomOperations.join('r1');
      await h.idle();
      await h.account.stop();
      expect(rejoin.fired, isTrue);

      // Zanim archiwum ruszy znowu: najnowsza strona pokoju i zdarzenie usunięcia
      // zbiorczego w nieotwartym pokoju.
      final store = LocalStore(h.db);
      await store.forgetWindowlessReplies('r1');
      await store.resetRoomMessages('r1');
      expect([
        for (final m in await h.stored('r1'))
          if (m.threadId == thread) m.text,
      ], hasLength(3));
      expect(await h.stored('r1'), hasLength(count));

      // Następne uruchomienie uzgadnia pokój jak po zwykłym powrocie.
      final server = h.server;
      await h.dispose();
      h = Harness(
        config: config,
        executor: NativeDatabase(file),
        server: server,
      );
      await h.connect();
      expect(await left(), isEmpty);
      expect(await h.stored('r1'), hasLength(count));
      expect((await h.stored('r1')).every((m) => m.archivedAt == null), isTrue);
      expect(
        (await archive().watchDownload().first).rooms['r1']?.phase,
        ArchiveDownloadPhase.done,
      );
    });

    group('kopie plików pokoju szyfrowanego nieznanego tutaj', () {
      /// Eksport konta z pokojem szyfrowanym r1 (odszyfrowane wiadomości) i r2.
      Future<List<ArchiveBatch>> exported() async {
        harness();
        await room('r1');
        await room('r2');
        await start();
        final batches = [
          await for (final batch in archive().exportBatches())
            ArchiveBatch(
              rooms: batch.rooms,
              left: batch.left,
              messages: [
                for (final m in batch.messages)
                  {
                    ...m,
                    if (m['rid'] == 'r1')
                      'e2e': E2eMessageState.encrypted.index,
                  },
              ],
            ),
        ];
        await h.dispose();
        return batches;
      }

      Set<String> ids(List<ArchiveBatch> batches, String rid) => {
        for (final b in batches)
          for (final m in b.messages)
            if (m['rid'] == rid) m['id']! as String,
      };

      Future<void> restore(List<ArchiveBatch> batches) async {
        for (final batch in batches) {
          await archive().restoreBatch(batch);
        }
      }

      test('pokój trafia do opuszczonych: kopie bez klucza pokoju są '
          'bezużyteczne', () async {
        final batches = await exported();
        h = Harness(config: config, server: FakeServer()..addRoom('r2'));
        await h.connect();
        await restore(batches);
        final r1 = ids(batches, 'r1');
        expect(await archive().lockedFileMessages(r1), r1);
        expect(await archive().lockedFileMessages(ids(batches, 'r2')), isEmpty);
      });

      test('konto bez żadnego pokoju: lista pokoi przyszła, choć bez '
          'subskrypcji', () async {
        final batches = await exported();
        h = Harness(config: config, server: FakeServer());
        await h.connect();
        await restore(batches);
        final r1 = ids(batches, 'r1');
        expect(await archive().lockedFileMessages(r1), r1);
      });

      test('przed listą pokoi z serwera kopie zostają: pokój może się okazać '
          'dołączony', () async {
        final batches = await exported();
        final server = h.server;
        h = Harness(config: config, server: server);
        await h.account.start();
        await restore(batches);
        final r1 = ids(batches, 'r1');
        expect(await archive().lockedFileMessages(r1), isEmpty);

        // Konto należy do pokoju: po liście pokoi to zwykły pokój.
        h.realtime.connect();
        await h.idle();
        expect(await left(), isEmpty);
        expect(await archive().lockedFileMessages(r1), isEmpty);
      });
    });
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

/// Wykonuje [action] zaraz po odczycie pokoi, do których konto wróciło
/// ([LocalStore.rejoinedRooms]), gdy taki pokój jest.
class _OnRejoin extends QueryInterceptor {
  Future<void> Function()? action;
  bool fired = false;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    final action = this.action;
    if (action != null &&
        rows.isNotEmpty &&
        statement.contains('JOIN subscriptions s')) {
      this.action = null;
      fired = true;
      unawaited(Zone.root.run(action));
    }
    return rows;
  }
}

/// Wykonuje zdarzenie zaraz po odczycie wiersza archiwum o danym id: wstawia je między
/// sprawdzenie a zapis, który na nim polega. Gdy sprawdzenie jest w transakcji, zdarzenie
/// czeka na jej koniec (po krótkiej chwili odczyt idzie dalej, a [done] kończy się później).
class _Between extends QueryInterceptor {
  String? _id;
  Future<void> Function()? _action;
  Future<void> done = Future.value();

  void after(String id, Future<void> Function() action) {
    _id = id;
    _action = action;
  }

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    final rows = await executor.runSelect(statement, args);
    final action = _action;
    if (action != null &&
        statement.contains('server_cache') &&
        args.contains(_id)) {
      _action = null;
      // Poza strefą transakcji odczytu: zdarzenie jest osobne, nie jej częścią.
      done = Zone.root.run(action);
      await Future.any([
        done,
        Future<void>.delayed(const Duration(milliseconds: 50)),
      ]);
    }
    return rows;
  }
}
