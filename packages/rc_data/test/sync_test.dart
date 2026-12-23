import 'dart:async';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

void main() {
  late Harness h;

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  group('wejście w connected', () {
    test('zdarzenia trafiają do bufora, potem REST, potem bufor', () async {
      h = Harness();
      h.server.addRoom('r1');
      final old = h.server.post('r1', 'stara');
      await h.messages.openRoom('r1');
      final gate = Completer<void>();
      h.server.gates['subscriptions'] = gate.future;

      await h.account.start();
      h.realtime.connect();
      await pumpEventQueue();
      expect(h.server.calls, ['subscriptions']);

      // W trakcie uzupełniania: subskrypcja o tym samym `_updatedAt`, ale innej treści niż w REST,
      // i nowa wiadomość. Bufor nałożony po REST wygrywa przy równym czasie.
      final sub = h.server.subs['sub-r1']!;
      h.realtime.emit(SubscriptionChanged(sub.copyWith(name: 'ze zdarzenia')));
      final live = Message(
        id: 'live',
        rid: 'r1',
        text: 'na żywo',
        ts: ms(h.server.clock + 5),
        updatedAt: ms(h.server.clock + 5),
        author: other,
      );
      h.realtime.emit(MessageChanged(live));
      h.realtime.emit(MessageChanged(old.copyWith(text: 'zmieniona')));
      await pumpEventQueue();
      expect(await h.db.select(h.db.subscriptions).get(), isEmpty);
      expect(await h.db.select(h.db.messages).get(), isEmpty);

      gate.complete();
      await h.idle();
      expect(h.server.calls, ['subscriptions', 'rooms', 'history r1']);
      final entry = await h.rooms.watchRoom('r1').first;
      expect(entry!.subscription.name, 'ze zdarzenia');
      expect(await h.timelineTexts('r1'), ['na żywo', 'zmieniona']);
    });

    test(
      'każde wejście w connected uzupełnia listę i otwarte pokoje',
      () async {
        h = Harness();
        h.server.addRoom('r1');
        await h.connect();
        await h.messages.openRoom('r1');
        expect(h.server.count('history'), 1);

        h.realtime.disconnect();
        h.server.post('r1', 'w czasie przerwy');
        h.server.addRoom('r2');
        await h.idle();
        expect(await h.timelineTexts('r1'), isEmpty);

        h.realtime.connect();
        await h.idle();
        expect(await h.timelineTexts('r1'), ['w czasie przerwy']);
        final rooms = await h.rooms.watchRooms().first;
        expect(rooms.map((r) => r.rid), unorderedEquals(['r1', 'r2']));
      },
    );

    test('bufor przerwanego połączenia nie przywraca usuniętej', () async {
      h = Harness();
      h.server.addRoom('r1');
      final x = h.server.post('r1', 'usunięta w przerwie');
      await h.messages.openRoom('r1');
      final gate = Completer<void>();
      h.server.gates['subscriptions'] = gate.future;
      await h.account.start();
      h.realtime.connect();
      await pumpEventQueue();
      h.realtime.emit(MessageChanged(x)); // w buforze, uzupełnienie trwa

      h.realtime.disconnect();
      h.server.remove(x.id); // zdarzenie przepada
      h.server.fail('history', const RcNetworkException('przerwane'));
      gate.complete();
      await pumpEventQueue(times: 50);
      expect(await h.roomSync('r1'), isNull);

      h.realtime.connect();
      await h.idle();
      expect(await h.timelineTexts('r1'), isEmpty);
    });
  });

  test(
    'zaproszenie: bez historii przed przyjęciem, po przyjęciu tak',
    () async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.post('r1', 'przed przyjęciem');
      h.server.updateSubscription(
        'r1',
        (sub) => sub.copyWith(
          status: SubscriptionStatus.invited,
          inviter: other,
          unread: 1,
          userMentions: 1,
        ),
      );
      await h.account.start();
      h.realtime.connect();
      await h.idle();
      await h.messages.openRoom('r1');
      await h.idle();
      expect(h.server.calls.where((c) => c.contains(' r1')), isEmpty);
      expect(await h.db.select(h.db.messages).get(), isEmpty);
      final entry = await h.rooms.watchRoom('r1').first;
      expect(entry!.subscription.isInvite, isTrue);
      expect(entry.subscription.inviter, other);

      // Po przyjęciu serwer zdejmuje status; pokój otwiera się od nowa.
      h.server.updateSubscription(
        'r1',
        (sub) => sub.copyWith(status: null, inviter: null),
      );
      await h.idle();
      await h.messages.closeRoom('r1');
      await h.messages.openRoom('r1');
      await h.idle();
      expect(await h.timelineTexts('r1'), ['przed przyjęciem']);
    },
  );

  test('najnowsza strona zastępuje wiadomości pokoju bez stanu', () async {
    h = Harness();
    h.server
      ..addRoom('r1')
      ..addRoom('r2');
    await h.connect();
    await h.messages.openRoom('r1');
    // Moja wiadomość z innego urządzenia przychodzi też z nieotwartego pokoju.
    final mine = h.server.post('r2', 'z telefonu', author: meRef);
    final kept = h.server.post('r2', 'zostaje', author: meRef);
    await h.idle();
    expect(await h.stored('r2'), hasLength(2));
    expect(await h.roomSync('r2'), isNull);

    h.server.remove(mine.id); // pokój nieobserwowany: bez zdarzenia
    await h.messages.openRoom('r2');
    expect(await h.timelineTexts('r2'), [kept.text]);
  });

  group('zapis po _id', () {
    setUp(() async {
      h = Harness();
      h.server.addRoom('r1');
      await h.connect();
      await h.messages.openRoom('r1');
    });

    Message version(String text, int updatedAt) => Message(
      id: 'x',
      rid: 'r1',
      text: text,
      ts: ms(100),
      updatedAt: ms(updatedAt),
      author: other,
    );

    test('starsza wersja nie zastępuje nowszej, równa tak', () async {
      h.realtime.emit(MessageChanged(version('v2', 200)));
      h.realtime.emit(MessageChanged(version('v1', 100)));
      await h.idle();
      expect(await h.timelineTexts('r1'), ['v2']);

      h.realtime.emit(MessageChanged(version('v2b', 200)));
      await h.idle();
      expect(await h.timelineTexts('r1'), ['v2b']);

      h.realtime.emit(MessageChanged(version('v3', 300)));
      h.realtime.emit(MessageChanged(version('v2', 200)));
      await h.idle();
      expect(await h.timelineTexts('r1'), ['v3']);
    });

    test('usunięta wiadomość nie wraca przez spóźnione zdarzenie', () async {
      h.realtime.emit(MessageChanged(version('v1', 100)));
      h.realtime.emit(const MessageDeleted('r1', 'x'));
      h.realtime.emit(MessageChanged(version('v1', 100)));
      h.realtime.emit(MessageChanged(version('v9', 900)));
      await h.idle();
      expect(await h.timelineTexts('r1'), isEmpty);
      expect(await h.db.select(h.db.tombstones).get(), hasLength(1));

      // Także wtedy, gdy spóźniona wersja przychodzi w uzupełnieniu przez REST.
      h.realtime.disconnect();
      h.server.messages['x'] = version('z serwera', 1000);
      h.realtime.connect();
      await h.idle();
      expect(await h.timelineTexts('r1'), isEmpty);
    });

    test('usunięcie wielu wiadomości', () async {
      h.realtime.emit(MessageChanged(version('a', 100)));
      h.realtime.emit(
        MessageChanged(version('b', 100).copyWith(id: 'y', ts: ms(101))),
      );
      h.realtime.emit(const MessagesDeleted('r1', ids: ['x', 'y']));
      await h.idle();
      expect(await h.timelineTexts('r1'), isEmpty);
    });
  });

  group('znaczniki synchronizacji', () {
    test(
      'tylko z czasu serwera, po wszystkich stronach, z zakładką 2 s',
      () async {
        h = Harness(
          config: const SyncConfig(
            syncPageSize: 2,
            retryDelay: Duration(milliseconds: 5),
          ),
        );
        h.server.addRoom('r1');
        for (var i = 0; i < 3; i++) {
          h.server.post('r1', 'p$i');
        }
        await h.connect();
        await h.messages.openRoom('r1');
        final first = (await h.roomSync('r1'))!.updatedCursor!;
        // Zegar serwera w atrapie jest w 1970 r.: znacznik nie mógł przyjść z zegara urządzenia.
        expect(
          first,
          h.server.roomMessages('r1').last.updatedAt!.millisecondsSinceEpoch,
        );
        expect(first, lessThan(DateTime.utc(2000).millisecondsSinceEpoch));

        h.realtime.disconnect();
        for (var i = 3; i < 8; i++) {
          h.server.post('r1', 'p$i');
        }
        h.server.edit('m00001', 'p0 po edycji');
        h.server.failAt['updatedMessages'] = {2: const RcNetworkException('x')};
        h.server.calls.clear();
        // Ponowienie (trzecie wywołanie) czeka na bramkę, więc stan po nieudanej drugiej
        // stronie sprawdzamy bez wyścigu z zegarem ściany ([SyncConfig.retryDelay]).
        final retry = Completer<void>();
        h.server.during = (method) {
          if (method == 'updatedMessages' &&
              h.server.count('updatedMessages') == 2) {
            h.server.gates['updatedMessages'] = retry.future;
          }
        };
        h.realtime.connect();
        while (h.server.count('updatedMessages') < 3) {
          await pumpEventQueue();
        }

        final from = '${first - 2000}';
        final updatedCalls = h.server.calls
            .where((c) => c.startsWith('updatedMessages'))
            .toList();
        expect(updatedCalls.first, 'updatedMessages r1 $from');
        // Po nieudanej drugiej stronie znacznik stoi w miejscu.
        expect((await h.roomSync('r1'))!.updatedCursor, first);

        retry.complete();
        await h.idle();
        final retried = h.server.calls
            .where((c) => c == 'updatedMessages r1 $from')
            .length;
        expect(retried, 2);
        final newest = h.server.messages.values
            .map((m) => m.updatedAt!.millisecondsSinceEpoch)
            .reduce((a, b) => a > b ? a : b);
        final state = (await h.roomSync('r1'))!;
        expect(state.updatedCursor, newest);
        expect(await h.timelineTexts('r1'), [
          'p7',
          'p6',
          'p5',
          'p4',
          'p3',
          'p2',
          'p1',
          'p0 po edycji',
        ]);
      },
    );

    test(
      'kolejna strona zaczyna się 1 ms wcześniej, powtórki nie odświeżają osi',
      () async {
        h = Harness(
          config: const SyncConfig(
            syncPageSize: 3,
            retryDelay: Duration(milliseconds: 5),
          ),
        );
        h.server.addRoom('r1');
        h.server.post('r1', 'start');
        await h.connect();
        await h.messages.openRoom('r1');
        h.realtime.disconnect();
        // Trzy wiadomości o tym samym `_updatedAt` na granicy strony: ostry kursor `$gt` zgubiłby trzecią.
        h.server.step = 0;
        h.server.clock += 5;
        final same = [
          for (var i = 0; i < 3; i++) h.server.post('r1', 'ten sam czas $i'),
        ];
        h.server.step = 1;
        final time = same.first.updatedAt!.millisecondsSinceEpoch;
        expect(same.map((m) => m.updatedAt!.millisecondsSinceEpoch), [
          time,
          time,
          time,
        ]);
        h.server.calls.clear();
        h.realtime.connect();
        await h.idle();
        expect(await h.timelineTexts('r1'), hasLength(4));
        final cursors = h.server.calls
            .where((c) => c.startsWith('updatedMessages'))
            .map((c) => int.parse(c.split(' ').last))
            .toList();
        expect(cursors[1], time - 1);

        final recorder = Recorder(h.messages.watchTimeline('r1'));
        await h.idle();
        expect(recorder.values, hasLength(1));
        h.realtime.disconnect();
        h.realtime.connect();
        await h.idle();
        // Zakładka powtórzyła wszystkie wiadomości, ale nic się nie zmieniło.
        expect(
          h.server.calls.where((c) => c.startsWith('updatedMessages')).length,
          greaterThan(cursors.length),
        );
        expect(recorder.values, hasLength(1));
        await recorder.cancel();
      },
    );

    test('wiadomości wysyłane i nieudane nie wpływają na znaczniki', () async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.post('r1', 'z serwera');
      await h.connect();
      await h.messages.openRoom('r1');
      final before = (await h.roomSync('r1'))!;

      h.server.fail('sendMessage', const RcForbiddenException('nie'));
      await h.messages.send('r1', 'nieudana');
      await h.idle();
      final gate = Completer<void>();
      h.server.gates['sendMessage'] = gate.future;
      await h.messages.send('r1', 'czeka');
      await pumpEventQueue();
      final local = await h.timeline('r1');
      expect(local.map((m) => m.delivery), [
        DeliveryStatus.pending,
        DeliveryStatus.failed,
        DeliveryStatus.sent,
      ]);

      h.realtime.disconnect();
      h.server.calls.clear();
      h.realtime.connect();
      await pumpEventQueue(times: 50);
      expect(
        h.server.calls,
        contains('updatedMessages r1 ${before.updatedCursor! - 2000}'),
      );
      final after = (await h.roomSync('r1'))!;
      expect(after.updatedCursor, before.updatedCursor);
      expect(after.deletedCursor, before.deletedCursor);
      expect(after.olderCursor, before.olderCursor);
      gate.complete();
      await h.idle();
    });
  });

  test('zbyt duża luka: wiadomości od nowa, niewysłane zostają', () async {
    h = Harness(
      config: const SyncConfig(
        syncPageSize: 3,
        historyPageSize: 10,
        retryDelay: Duration(milliseconds: 5),
      ),
    );
    h.server.addRoom('r1');
    for (var i = 0; i < 5; i++) {
      h.server.post('r1', 'stara $i');
    }
    await h.connect();
    await h.messages.openRoom('r1');
    h.server.fail('sendMessage', const RcForbiddenException('nie'));
    final failedId = await h.messages.send('r1', 'niewysłana');
    await h.idle();

    h.realtime.disconnect();
    for (var i = 0; i < 50; i++) {
      h.server.post('r1', 'nowa $i');
    }
    h.server.calls.clear();
    h.realtime.connect();
    await h.idle();

    expect(h.server.count('updatedMessages'), 20);
    expect(h.server.count('history'), 1);
    final stored = await h.stored('r1');
    expect(stored.where((m) => m.text.startsWith('stara')), isEmpty);
    expect(
      stored.where((m) => m.delivery == DeliveryStatus.sent),
      hasLength(10),
    );
    expect((await h.local(failedId))!.delivery, DeliveryStatus.failed);
    expect((await h.roomSync('r1'))!.hasOlder, isTrue);

    // Historia dociąga resztę.
    while (await h.messages.loadOlder('r1')) {}
    expect(
      (await h.stored('r1')).where((m) => m.delivery == DeliveryStatus.sent),
      hasLength(55),
    );
  });

  test(
    'zbyt duża luka: czekająca, która jednak doszła, staje się wysłana',
    () async {
      h = Harness(
        config: const SyncConfig(
          syncPageSize: 3,
          historyPageSize: 10,
          retryDelay: Duration(milliseconds: 5),
        ),
      );
      h.server
        ..addRoom('r1')
        ..post('r1', 'stara');
      await h.connect();
      await h.messages.openRoom('r1');

      // W przerwie: serwer zapisał wiadomość, ale odpowiedź i sprawdzenie przepadły. Leży
      // w środku luki za dużej na `chat.syncMessages`, której pobrany od nowa pokój nie obejmuje.
      h.realtime.disconnect();
      for (var i = 0; i < 70; i++) {
        h.server.post('r1', 'przed $i');
      }
      h.server
        ..fail(
          'sendMessage',
          const RcNetworkException('zerwane'),
          afterApply: true,
        )
        ..fail('message', const RcNetworkException('zerwane'));
      final id = await h.messages.send('r1', 'doszła');
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.waiting);
      for (var i = 0; i < 15; i++) {
        h.server.post('r1', 'po $i');
      }

      h.server.calls.clear();
      h.realtime.connect();
      await h.idle();
      expect(h.server.count('updatedMessages'), 20);
      expect(h.server.count('history'), 1);

      // Jest na serwerze, więc nie czeka (bez dubla); starsza niż pobrana strona, więc poza osią.
      expect(
        h.server.messages.values.where((m) => m.text == 'doszła'),
        hasLength(1),
      );
      // Wysłana mogła już zniknąć z bazy razem z resztą pokoju pobieranego od nowa.
      final local = await h.local(id);
      if (local != null) expect(local, h.server.messages[id]);
      expect(await h.timelineTexts('r1'), isNot(contains('doszła')));
    },
  );

  test('luka mniejsza niż 20 stron nie czyści pokoju', () async {
    h = Harness(
      config: const SyncConfig(
        syncPageSize: 3,
        historyPageSize: 10,
        retryDelay: Duration(milliseconds: 5),
      ),
    );
    h.server.addRoom('r1');
    h.server.post('r1', 'stara');
    await h.connect();
    await h.messages.openRoom('r1');
    h.realtime.disconnect();
    for (var i = 0; i < 30; i++) {
      h.server.post('r1', 'nowa $i');
    }
    h.server.calls.clear();
    h.realtime.connect();
    await h.idle();
    expect(h.server.count('history'), 0);
    expect(await h.stored('r1'), hasLength(31));
  });

  group('lista pokoi', () {
    test(
      'removedIds subskrypcji to id subskrypcji; pokój znika z nią',
      () async {
        h = Harness();
        h.server
          ..addRoom('r1')
          ..addRoom('r2')
          ..addRoom('r3');
        h.server.post('r1', 'w r1');
        await h.connect();
        await h.messages.openRoom('r1');
        expect(await h.timelineTexts('r1'), ['w r1']);

        h.realtime.disconnect();
        h.server.kick('r1');
        h.realtime.connect();
        await h.idle();
        expect(
          h.server.calls.where((c) => c.startsWith('subscriptions ')),
          isNotEmpty,
        );
        expect(await h.rooms.watchRoom('r1').first, isNull);
        expect(await h.db.select(h.db.rooms).get(), hasLength(2));
        expect(await h.stored('r1'), isEmpty);
        expect(await h.roomSync('r1'), isNull);

        // Zdarzenie: id subskrypcji bez `rid`.
        h.realtime.emit(const SubscriptionRemoved(id: 'sub-r2'));
        // Id pokoju zamiast id subskrypcji niczego nie usuwa.
        h.realtime.emit(const SubscriptionRemoved(id: 'r3'));
        await h.idle();
        final rooms = await h.rooms.watchRooms().first;
        expect(rooms.map((r) => r.rid), ['r3']);
        expect(await h.db.select(h.db.rooms).get(), hasLength(1));
      },
    );

    test('pokoje od ostatnio aktywnego, bez ukrytych', () async {
      h = Harness();
      h.server
        ..addRoom('a')
        ..addRoom('b')
        ..addRoom('c');
      h.server.post('a', 'najnowsza w a');
      h.server.updateSubscription('c', (s) => s.copyWith(open: false));
      await h.connect();
      final rooms = await h.rooms.watchRooms().first;
      expect(rooms.map((r) => r.rid), ['a', 'b']);
      expect(await h.rooms.watchRoom('c').first, isNotNull);
      // Szukanie pokoi znajduje też ukryte.
      final all = await h.rooms.watchRooms(includeHidden: true).first;
      expect(all.map((r) => r.rid), unorderedEquals(['a', 'b', 'c']));
    });

    test('pełna lista przy pierwszej synchronizacji, potem delta', () async {
      h = Harness();
      h.server.addRoom('r1');
      await h.connect();
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      final calls = h.server.calls
          .where((c) => c.startsWith('subscriptions'))
          .toList();
      expect(calls.first, 'subscriptions');
      final mark = h.server.subs['sub-r1']!.updatedAt!.millisecondsSinceEpoch;
      expect(calls.last, 'subscriptions ${mark - 2000}');
    });
  });

  group('błąd REST podczas synchronizacji', () {
    test('nie zrywa połączenia, jest ponawiany', () async {
      h = Harness(
        config: const SyncConfig(retryDelay: Duration(milliseconds: 30)),
      );
      h.server.addRoom('r1');
      h.server.fail('subscriptions', const RcNetworkException('timeout'));
      await h.account.start();
      h.realtime.connect();
      await pumpEventQueue(times: 50);
      expect(h.server.count('subscriptions'), 1);
      expect(await h.rooms.watchRoom('r1').first, isNull);

      // Bez czekania na ponowienie zdarzenia są już nakładane na żywo.
      final sub = h.server.subs['sub-r1']!;
      h.realtime.emit(SubscriptionChanged(sub));
      await pumpEventQueue();
      expect(await h.rooms.watchRoom('r1').first, isNotNull);

      await h.idle();
      expect(h.server.count('subscriptions'), 2);
      expect(h.realtime.calls, isNot(contains('stop')));
      expect(h.realtime.calls, isNot(contains('reconnectNow')));
      expect(h.realtime.status, RealtimeStatus.connected);
    });

    test('błąd pokoju też jest ponawiany', () async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.post('r1', 'treść');
      h.server.fail('history', const RcApiException('500', statusCode: 500));
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      expect(h.server.count('history'), 2);
      expect(await h.timelineTexts('r1'), ['treść']);
    });

    test('odrzucony token nie jest ponawiany', () async {
      h = Harness();
      h.server.fail('subscriptions', const RcUnauthorizedException('401'));
      await h.connect();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(h.server.count('subscriptions'), 1);
    });
  });

  group('strony zmian', () {
    test(
      'usunięcia o jednym _deletedAt ponad stronę: brak postępu, pokój od nowa',
      () async {
        h = Harness(
          config: const SyncConfig(
            syncPageSize: 3,
            historyPageSize: 20,
            retryDelay: Duration(milliseconds: 5),
          ),
        );
        h.server.addRoom('r1');
        final posted = [for (var i = 0; i < 8; i++) h.server.post('r1', 'w$i')];
        await h.connect();
        await h.messages.openRoom('r1');
        h.realtime.disconnect();
        // Jak `rooms.cleanHistory`: jedna partia z identycznym `_deletedAt`, bez zdarzenia.
        h.server.removeMany('r1', [
          for (final m in posted.take(5)) m.id,
        ], sameTime: true);
        h.server.calls.clear();
        h.realtime.connect();
        await h.idle();

        final deleted = h.server.calls
            .where((c) => c.startsWith('deletedMessages'))
            .toList();
        // Druga strona wraca z tym samym kursorem: dalej się nie da.
        expect(deleted, hasLength(2));
        expect(h.server.count('history'), 1);
        expect(await h.timelineTexts('r1'), ['w7', 'w6', 'w5']);
      },
    );

    group('po pobraniu pokoju od nowa', () {
      late List<Message> posted;

      setUp(() async {
        h = Harness(
          config: const SyncConfig(
            syncPageSize: 3,
            historyPageSize: 20,
            retryDelay: Duration(milliseconds: 5),
          ),
        );
        h.server.addRoom('r1');
        posted = [for (var i = 0; i < 8; i++) h.server.post('r1', 'w$i')];
        await h.connect();
        await h.messages.openRoom('r1');
        h.realtime.disconnect();
        h.server.removeMany('r1', [
          for (final m in posted.take(5)) m.id,
        ], sameTime: true);
        h.server.calls.clear();
      });

      test(
        'zdarzenie z bufora nie przywraca wiadomości usuniętej w luce',
        () async {
          final gate = Completer<void>();
          h.server.gates['subscriptions'] = gate.future;
          h.realtime.connect();
          await pumpEventQueue();
          // Stara wersja, która dotarła w trakcie uzupełniania, a potem duplikat. Obie spoza
          // pierwszej strony usunięć, więc bez znaczników usunięcia.
          h.realtime.emit(MessageChanged(posted[3]));
          gate.complete();
          await h.idle();
          expect(h.server.count('history'), 1);
          h.realtime.emit(MessageChanged(posted[4]));
          await h.idle();
          expect(await h.timelineTexts('r1'), ['w7', 'w6', 'w5']);
          // Nowsza wersja wiadomości, której nie ma lokalnie, przechodzi.
          final fresh = h.server.post('r1', 'nowa');
          h.realtime.emit(MessageChanged(fresh));
          await h.idle();
          expect(await h.timelineTexts('r1'), ['nowa', 'w7', 'w6', 'w5']);
        },
      );

      test(
        'nowa wiadomość z tego samego ms co płot: rozstrzyga serwer',
        () async {
          h.realtime.connect();
          await h.idle();
          expect(h.server.count('history'), 1);
          // Zegar serwera stoi: nowa wiadomość ma ms usunięć, od których stanął płot.
          h.server.step = 0;
          final fresh = h.server.post('r1', 'w tym samym ms');
          expect(fresh.ts, h.server.trash[posted.first.id]!.deletedAt);
          await h.idle();
          expect(h.server.calls, contains('message ${fresh.id}'));
          expect(await h.timelineTexts('r1'), [
            'w tym samym ms',
            'w7',
            'w6',
            'w5',
          ]);
          // Usunięta w luce z tego samego ms nie wraca.
          h.realtime.emit(
            MessageChanged(posted[4].copyWith(updatedAt: fresh.ts)),
          );
          await h.idle();
          expect(await h.local(posted[4].id), isNull);
        },
      );

      test('spóźniona edycja wiadomości usuniętej za grupą, od której stanął płot, '
          'jej nie wskrzesza', () async {
        // W tej samej luce, po grupie usunięć: edycja w7 i jej usunięcie. Usunięcie leży za
        // grupą, na której stanęło stronicowanie, więc nie ma znacznika usunięcia, a wersja
        // edycji jest nowsza niż płot.
        final edited = h.server.edit(posted[7].id, 'edycja');
        h.server.remove(posted[7].id);
        h.realtime.connect();
        await h.idle();
        expect(h.server.count('history'), 1);
        expect(await h.timelineTexts('r1'), ['w6', 'w5']);

        h.realtime.emit(MessageChanged(edited));
        await h.idle();
        expect(await h.local(posted[7].id), isNull);
        expect(await h.timelineTexts('r1'), ['w6', 'w5']);
        // Nowa wiadomość dalej przechodzi bez pytania serwera.
        final fresh = h.server.post('r1', 'nowa');
        h.server.calls.clear();
        h.realtime.emit(MessageChanged(fresh));
        await h.idle();
        expect(await h.timelineTexts('r1'), ['nowa', 'w6', 'w5']);
        expect(h.server.calls, isEmpty);
      });

      test(
        'kolejne uzupełnienie omija grupę zamiast znów pobierać pokój',
        () async {
          h.realtime.connect();
          await h.idle();
          expect(h.server.count('history'), 1);
          final deletedAt =
              h.server.trash[posted.first.id]!.deletedAt.millisecondsSinceEpoch;
          h.server.post('r1', 'w8');
          h.realtime.disconnect();
          h.server.calls.clear();
          h.realtime.connect();
          await h.idle();
          expect(h.server.count('history'), 0);
          expect(h.server.calls, contains('deletedMessages r1 $deletedAt'));
          expect(await h.timelineTexts('r1'), ['w8', 'w7', 'w6', 'w5']);
        },
      );
    });

    test(
      'odpowiedź w wątku usunięta w luce nie wraca spóźnionym zdarzeniem',
      () async {
        h = Harness(
          config: const SyncConfig(
            syncPageSize: 3,
            historyPageSize: 20,
            retryDelay: Duration(milliseconds: 5),
          ),
        );
        h.server.addRoom('r1');
        final parent = h.server.post('r1', 'rodzic');
        final replies = [
          for (var i = 0; i < 5; i++)
            h.server.post('r1', 'o$i', threadId: parent.id),
        ];
        await h.connect();
        await h.messages.openRoom('r1');
        await h.idle();
        h.realtime.disconnect();
        h.server.removeMany('r1', [
          for (final m in replies) m.id,
        ], sameTime: true);
        h.realtime.connect();
        await h.idle();
        expect(h.server.count('history'), 2);
        h.realtime.emit(MessageChanged(replies.last));
        await h.idle();
        expect(await h.local(replies.last.id), isNull);
      },
    );

    test(
      'spóźniona edycja odpowiedzi usuniętej za grupą, od której stanął płot, '
      'jej nie wskrzesza (wątek otwarty i bez okna)',
      () async {
        h = Harness(
          config: const SyncConfig(
            syncPageSize: 3,
            historyPageSize: 20,
            retryDelay: Duration(milliseconds: 5),
          ),
        );
        h.server.addRoom('r1');
        final bulk = [for (var i = 0; i < 5; i++) h.server.post('r1', 'w$i')];
        final open = h.server.post('r1', 'otwarty');
        final closed = h.server.post('r1', 'bez okna');
        final o0 = h.server.post('r1', 'o0', threadId: open.id);
        final o1 = h.server.post('r1', 'o1', threadId: open.id);
        await h.connect();
        await h.messages.openRoom('r1');
        await h.threads.openThread('r1', open.id);
        // Odpowiedź na żywo w wątku, którego nikt nie otworzył: w bazie, bez okna.
        final z0 = h.server.post('r1', 'z0', threadId: closed.id);
        await h.idle();
        expect(await h.local(z0.id), isNotNull);

        // W luce: grupa usunięć ponad stronę, potem edycje i usunięcia odpowiedzi (bez
        // zmiany rodziców), za grupą, więc bez znaczników usunięcia.
        h.realtime.disconnect();
        h.server.removeMany('r1', [for (final m in bulk) m.id], sameTime: true);
        final editedO1 = h.server.edit(o1.id, 'o1 po edycji');
        final editedZ0 = h.server.edit(z0.id, 'z0 po edycji');
        h.server.removeMany('r1', [o1.id, z0.id]);
        h.realtime.connect();
        await h.idle();
        expect(h.server.count('history'), 2);
        expect(await h.replyTexts('r1', open.id), ['o0']);

        h.realtime
          ..emit(MessageChanged(editedO1))
          ..emit(MessageChanged(editedZ0));
        await h.idle();
        expect(await h.local(o1.id), isNull);
        expect(await h.local(z0.id), isNull);
        expect(await h.replyTexts('r1', open.id), ['o0']);
        expect(await h.local(o0.id), isNotNull);

        // Nowa odpowiedź przechodzi bez pytania serwera.
        final fresh = h.server.post('r1', 'nowa', threadId: open.id);
        h.server.calls.clear();
        h.realtime.emit(MessageChanged(fresh));
        await h.idle();
        expect(await h.replyTexts('r1', open.id), ['o0', 'nowa']);
        expect(h.server.calls, isEmpty);
      },
    );

    test('najnowsza strona zapomina odpowiedzi w wątkach bez okna '
        '(pusta oś, rodzic usunięty zbiorczo)', () async {
      h = Harness();
      h.server.addRoom('r1');
      await h.connect();
      await h.messages.openRoom('r1');
      final parent = h.server.post('r1', 'rodzic');
      final edited = h.server.post('r1', 'zmieniona', threadId: parent.id);
      final removed = h.server.post('r1', 'usunięta', threadId: parent.id);
      final open = h.server.post('r1', 'otwarty');
      final kept = h.server.post('r1', 'w oknie', threadId: open.id);
      await h.threads.openThread('r1', open.id);
      await h.idle();
      expect(await h.local(edited.id), isNotNull);
      expect(await h.local(removed.id), isNotNull);

      // W przerwie: rodzic usunięty zbiorczo (odpowiedzi zostają bez niego), jedna
      // odpowiedź zmieniona, druga usunięta. Pokój bez wiadomości na osi nie ma znacznika
      // zmian, więc uzupełnienie to tylko najnowsza strona, bez odpowiedzi w wątkach.
      h.realtime.disconnect();
      h.server
        ..removeMany('r1', [parent.id, open.id])
        ..toggleReactionOnServer(edited.id, ':tada:', 'inny')
        ..removeMany('r1', [removed.id]);
      h.realtime.connect();
      await h.idle();

      // Niewidoczne i nieaktualne: zapomniane (otwarcie wątku pobrałoby je od nowa).
      expect(await h.local(edited.id), isNull);
      expect(await h.local(removed.id), isNull);
      // Odpowiedź w otwartym wątku zostaje.
      expect(await h.local(kept.id), isNotNull);
    });

    test('rozmiar strony przycięty do 100 jak w REST', () async {
      h = Harness(
        config: const SyncConfig(
          syncPageSize: 500,
          retryDelay: Duration(milliseconds: 5),
        ),
      );
      h.server.addRoom('r1');
      h.server.post('r1', 'start');
      await h.connect();
      await h.messages.openRoom('r1');
      h.realtime.disconnect();
      for (var i = 0; i < 250; i++) {
        h.server.post('r1', 'n$i');
      }
      h.server.calls.clear();
      h.realtime.connect();
      await h.idle();
      expect(h.server.count('updatedMessages'), 3);
      expect(h.server.count('history'), 0);
      expect(await h.stored('r1'), hasLength(251));
    });
  });

  group('start obserwacji pokoju', () {
    test('openRoom czeka na RoomWatchStarted i uzupełnia pokój raz', () async {
      h = Harness(
        config: const SyncConfig(
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(minutes: 5),
        ),
      );
      h.server.addRoom('r1');
      h.server.post('r1', 'a');
      await h.connect();
      h.realtime.delayWatch = true;
      h.server.calls.clear();
      var opened = false;
      final open = h.messages.openRoom('r1').then((_) => opened = true);
      await pumpEventQueue();
      expect(opened, isFalse);
      expect(h.server.calls, isEmpty, reason: 'bez REST przed startem');

      // Zmiana z okna przed startem subskrypcji: zdarzenie nie dotrze.
      h.server.post('r1', 'b');
      h.realtime.startWatches();
      await open;
      await h.idle();
      expect(h.server.calls, ['history r1']);
      expect(await h.timelineTexts('r1'), ['b', 'a']);
    });

    test('dane lokalne widać od razu, bez czekania na start', () async {
      h = Harness(
        config: const SyncConfig(
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(minutes: 5),
        ),
      );
      h.server.addRoom('r1');
      h.server.post('r1', 'lokalna');
      await h.connect();
      await h.messages.openRoom('r1');
      await h.messages.closeRoom('r1');
      h.realtime.delayWatch = true;
      unawaited(h.messages.openRoom('r1'));
      expect(await h.timelineTexts('r1'), ['lokalna']);
      h.realtime.startWatches();
      await h.idle();
    });

    test('start po czasie oczekiwania: drugie uzupełnienie bez ponownego połączenia', () async {
      h = Harness();
      h.server.addRoom('r1');
      h.server.post('r1', 'a');
      final b = h.server.post('r1', 'b');
      await h.connect();
      h.realtime.delayWatch = true;
      await h.messages.openRoom('r1');
      expect(await h.timelineTexts('r1'), ['b', 'a']);

      // Subskrypcje jeszcze nie działają (np. limit): zmiany nie docierają.
      h.server.post('r1', 'c');
      h.server.edit('m00001', 'a po edycji');
      h.server.remove(b.id);
      await h.idle();
      expect(await h.timelineTexts('r1'), ['b', 'a']);

      h.realtime.startWatches();
      await h.idle();
      expect(await h.timelineTexts('r1'), ['c', 'a po edycji']);
      expect(h.realtime.calls.where((c) => c == 'start'), hasLength(1));
      expect(h.server.count('subscriptions'), 1);
    });

    test(
      'start w trakcie uzupełnienia po czasie oczekiwania: jeszcze jedno',
      () async {
        h = Harness();
        h.server.addRoom('r1');
        h.server.post('r1', 'a');
        await h.connect();
        h.realtime.delayWatch = true;
        final gate = Completer<void>();
        // Serwer już odczytał stan, odpowiedź jeszcze nie dotarła.
        h.server.responseGates['history'] = gate.future;
        final open = h.messages.openRoom('r1');
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(h.server.calls.last, 'history r1');
        // Uzupełnienie trwa; obserwacja rusza, a zmiana z okna już do niego nie trafi.
        h.realtime.startWatches();
        h.server.messages['m00001'] = h.server.messages['m00001']!.copyWith(
          text: 'po cichu',
          updatedAt: h.server.tick(),
        );
        gate.complete();
        await open;
        await h.idle();
        expect(await h.timelineTexts('r1'), ['po cichu']);
      },
    );

    test(
      'RoomWatchStarted zamkniętego pokoju albo bez połączenia nic nie robi',
      () async {
        h = Harness();
        h.server.addRoom('r1');
        await h.connect();
        h.server.calls.clear();
        h.realtime.emit(const RoomWatchStarted('r1'));
        await h.idle();
        await h.messages.openRoom('r1');
        h.realtime.disconnect();
        h.server.calls.clear();
        h.realtime.emit(const RoomWatchStarted('r1'));
        await h.idle();
        expect(h.server.calls, isEmpty);
      },
    );

    test('ponowne wejście w connected (subskrypcja użytkownika po limicie) uzupełnia listę', () async {
      h = Harness();
      h.server.addRoom('r1');
      await h.connect();
      // Zmiany listy, których zdarzenia przepadły, bo subskrypcja użytkownika nie działała;
      // atrapa gubi je poza stanem connected. Potem ponowne wejście w connected.
      h.realtime.setStatus(RealtimeStatus.connecting);
      h.server.addRoom('r2');
      h.server.updateSubscription('r1', (s) => s.copyWith(unread: 3));
      h.realtime.connect();
      await h.idle();
      final rooms = await h.rooms.watchRooms().first;
      expect(rooms.map((r) => r.subscription.rid).toSet(), {'r1', 'r2'});
      expect(
        rooms
            .singleWhere((r) => r.subscription.rid == 'r1')
            .subscription
            .unread,
        3,
      );
    });
  });

  group('usunięcie bez listy id', () {
    test('otwarty pokój: usunięte z kosza serwera, spóźnione zdarzenie ich nie wskrzesza', () async {
      h = Harness();
      h.server.addRoom('r1');
      final a = h.server.post('r1', 'a');
      h.server.post('r1', 'b');
      await h.connect();
      await h.messages.openRoom('r1');
      h.server.removeMany('r1', [a.id], withIds: false);
      await h.idle();
      expect(await h.timelineTexts('r1'), ['b']);
      expect(h.server.count('history'), 1);
      expect(h.server.count('deletedMessages'), 1);
      // Duplikat dawnego zdarzenia, np. z innej subskrypcji.
      h.realtime.emit(MessageChanged(a));
      await h.idle();
      expect(await h.timelineTexts('r1'), ['b']);
    });

    test('nieotwarty pokój: wiadomości od nowa przy otwarciu', () async {
      h = Harness();
      h.server.addRoom('r1');
      final a = h.server.post('r1', 'a');
      h.server.post('r1', 'b');
      await h.connect();
      await h.messages.openRoom('r1');
      await h.messages.closeRoom('r1');
      h.server.removeMany('r1', [a.id], withIds: false);
      h.realtime.emit(const MessagesDeleted('r1'));
      await h.idle();
      expect(await h.timelineTexts('r1'), isEmpty);
      await h.messages.openRoom('r1');
      expect(await h.timelineTexts('r1'), ['b']);
      expect(h.server.count('history'), 2);
    });
  });

  group('przypięcie z innej sesji', () {
    test(
      'wiadomość systemowa message_pinned uzupełnia otwarty pokój',
      () async {
        h = Harness();
        h.server.addRoom('r1');
        final a = h.server.post('r1', 'a');
        await h.connect();
        await h.messages.openRoom('r1');
        // Jak serwer 9.1.2: przypięta wiadomość zmienia się bez zdarzenia, przychodzi tylko
        // wiadomość systemowa, która nie wskazuje przypiętej.
        h.server.messages[a.id] = a.copyWith(
          pinned: true,
          updatedAt: h.server.tickAfter(a.updatedAt),
        );
        final now = h.server.tick();
        final pinnedNotice = Message(
          id: 'sys-pin',
          rid: 'r1',
          ts: now,
          updatedAt: now,
          author: other,
          systemType: 'message_pinned',
        );
        h.server.messages[pinnedNotice.id] = pinnedNotice;
        h.realtime.emit(MessageChanged(pinnedNotice));
        await h.idle();
        final timeline = await h.messages.watchTimeline('r1').first;
        expect(timeline.singleWhere((m) => m.id == a.id).pinned, isTrue);
      },
    );
  });

  group('zamiana zespołu w kanał z innej sesji', () {
    test(
      'wiadomość systemowa user-converted-to-channel odświeża pokój',
      () async {
        h = Harness();
        h.server.addRoom('r1');
        h.server.changeRoom(
          'r1',
          (r) => r.copyWith(teamId: 't1', teamMain: true),
        );
        await h.connect();
        await h.messages.openRoom('r1');
        expect((await h.rooms.watchRoom('r1').first)!.room!.teamMain, isTrue);
        // Jak serwer 9.1.2 (`Rooms.unsetTeamId`): pokój zmienia się bez zdarzenia, przychodzi
        // tylko wiadomość systemowa.
        final room = h.server.roomStore['r1']!;
        h.server.roomStore['r1'] = room.copyWith(
          teamId: null,
          teamMain: false,
          updatedAt: h.server.tickAfter(room.updatedAt),
        );
        final now = h.server.tick();
        final notice = Message(
          id: 'sys-convert',
          rid: 'r1',
          ts: now,
          updatedAt: now,
          author: other,
          text: 'r1',
          systemType: 'user-converted-to-channel',
        );
        h.server.messages[notice.id] = notice;
        h.realtime.emit(MessageChanged(notice));
        await h.idle();
        final entry = (await h.rooms.watchRoom('r1').first)!;
        expect(entry.room!.teamMain, isFalse);
        expect(entry.room!.teamId, isNull);
      },
    );
  });

  group('historia', () {
    setUp(() async {
      h = Harness(
        config: const SyncConfig(
          historyPageSize: 4,
          retryDelay: Duration(milliseconds: 5),
        ),
      );
      h.server.addRoom('r1');
      h.server.step = 0; // wszystkie o tym samym czasie: kolejność po `_id`
      for (var i = 0; i < 10; i++) {
        h.server.post('r1', 'h$i');
      }
      h.server.step = 1;
      await h.connect();
      await h.messages.openRoom('r1');
    });

    test('starsze strony bez powtórek, fałsz na początku historii', () async {
      expect(await h.timelineTexts('r1'), ['h9', 'h8', 'h7', 'h6']);
      var pages = 0;
      while (await h.messages.loadOlder('r1')) {
        pages++;
      }
      expect(pages, 1);
      expect(await h.timelineTexts('r1'), [for (var i = 9; i >= 0; i--) 'h$i']);
      expect(await h.messages.loadOlder('r1'), isFalse);
    });

    test('zmiana wiadomości spoza pobranej historii nie robi dziury', () async {
      h.server.edit('m00002', 'stara po edycji');
      await h.idle();
      expect(await h.timelineTexts('r1'), ['h9', 'h8', 'h7', 'h6']);
      h.realtime.disconnect();
      h.realtime.connect();
      await h.idle();
      expect(await h.timelineTexts('r1'), ['h9', 'h8', 'h7', 'h6']);
      while (await h.messages.loadOlder('r1')) {}
      expect(
        (await h.timeline('r1')).firstWhere((m) => m.id == 'm00002').text,
        'stara po edycji',
      );
    });
  });
}
