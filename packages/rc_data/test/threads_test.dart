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

  /// Pokój z rodzicem wątku i [replies] odpowiedziami `o0`…; strona odpowiedzi 4.
  Future<Message> setUpThread({int replies = 10, int before = 0}) async {
    h = Harness(
      config: const SyncConfig(
        historyPageSize: 5,
        threadPageSize: 4,
        threadPageOverlap: 1,
        retryDelay: Duration(milliseconds: 5),
        roomWatchWait: Duration(milliseconds: 5),
      ),
    );
    h.server.addRoom('r1');
    for (var i = 0; i < before; i++) {
      h.server.post('r1', 'przed $i');
    }
    final parent = h.server.post('r1', 'rodzic', author: meRef);
    for (var i = 0; i < replies; i++) {
      h.server.post('r1', 'o$i', threadId: parent.id);
    }
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    return parent;
  }

  List<String> range(int from, int to) => [
    for (var i = from; i <= to; i++) 'o$i',
  ];

  test('otwarcie: najnowsza strona, starsze stronami do początku', () async {
    final parent = await setUpThread();
    var snapshot = await h.thread('r1', parent.id);
    expect(snapshot.loaded, isFalse);
    expect(snapshot.parent!.text, 'rodzic');

    await h.threads.openThread('r1', parent.id);
    await h.idle();
    snapshot = await h.thread('r1', parent.id);
    expect(snapshot.loaded, isTrue);
    expect(snapshot.hasOlder, isTrue);
    expect([for (final m in snapshot.replies) m.text], range(6, 9));
    expect(snapshot.parent!.threadCount, 10);

    // Strona zachodzi na okno o jedną odpowiedź.
    expect(await h.threads.loadOlderReplies('r1', parent.id), isTrue);
    expect(await h.replyTexts('r1', parent.id), range(3, 9));
    expect(await h.threads.loadOlderReplies('r1', parent.id), isFalse);
    expect(await h.replyTexts('r1', parent.id), range(0, 9));
    expect((await h.thread('r1', parent.id)).hasOlder, isFalse);
    expect(await h.threads.loadOlderReplies('r1', parent.id), isFalse);
  });

  test('odpowiedź na żywo przed otwarciem: bez luki i bez powtórki', () async {
    final parent = await setUpThread();
    final live = h.server.post('r1', 'na żywo', threadId: parent.id);
    await h.idle();
    // Jest w bazie, ale wątek bez okna jej nie pokazuje: pod nią brakuje o0…o9.
    expect(await h.local(live.id), isNotNull);
    expect(await h.replyTexts('r1', parent.id), isEmpty);

    await h.threads.openThread('r1', parent.id);
    await h.idle();
    expect(await h.replyTexts('r1', parent.id), [...range(7, 9), 'na żywo']);
    while (await h.threads.loadOlderReplies('r1', parent.id)) {}
    expect(await h.replyTexts('r1', parent.id), [...range(0, 9), 'na żywo']);
  });

  test(
    'odpowiedź pokazana na kanale, starsza niż okno, czeka na stronę',
    () async {
      h = Harness(
        config: const SyncConfig(
          historyPageSize: 5,
          threadPageSize: 4,
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(milliseconds: 5),
        ),
      );
      h.server.addRoom('r1');
      final parent = h.server.post('r1', 'rodzic');
      h.server.post(
        'r1',
        'na kanale',
        threadId: parent.id,
        showInChannel: true,
      );
      for (var i = 0; i < 6; i++) {
        h.server.post('r1', 'o$i', threadId: parent.id);
      }
      await h.connect();
      await h.messages.openRoom('r1');
      await h.idle();
      // Historia pokoju przyniosła odpowiedź z kanału.
      expect(await h.timelineTexts('r1'), ['na kanale', 'rodzic']);
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      expect(await h.replyTexts('r1', parent.id), range(2, 5));
      while (await h.threads.loadOlderReplies('r1', parent.id)) {}
      expect(await h.replyTexts('r1', parent.id), [
        'na kanale',
        ...range(0, 5),
      ]);
    },
  );

  test(
    'wiele usunięć na serwerze: starsza strona cofa się, bez luki',
    () async {
      final parent = await setUpThread(replies: 12);
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      expect(await h.replyTexts('r1', parent.id), range(8, 11));
      // Usunięcia bez zdarzeń (zamknięty pokój i wątek): przesunięcie liczone z okna jest za duże.
      await h.threads.closeThread('r1', parent.id);
      await h.messages.closeRoom('r1');
      await h.idle();
      for (final id in [
        for (final m in h.server.threadReplies(parent.id))
          if (['o4', 'o5', 'o6', 'o9'].contains(m.text)) m.id,
      ]) {
        h.server.remove(id);
      }
      while (await h.threads.loadOlderReplies('r1', parent.id)) {}
      expect(await h.replyTexts('r1', parent.id), [
        ...range(0, 3),
        'o7',
        'o8',
        'o10',
        'o11',
      ]);
    },
  );

  test(
    'ponowne otwarcie: zmiany od znacznika (chat.syncThreadMessages)',
    () async {
      final parent = await setUpThread(replies: 3);
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      await h.threads.closeThread('r1', parent.id);
      await h.messages.closeRoom('r1');
      await h.idle();
      final replies = h.server.threadReplies(parent.id);
      h.server.edit(replies[0].id, 'o0 po edycji');
      h.server.remove(replies[1].id);
      h.server.post('r1', 'nowa', threadId: parent.id);
      final before = h.server.count('threadMessages');

      await h.threads.openThread('r1', parent.id);
      await h.idle();
      expect(h.server.count('threadMessages'), before);
      expect(h.server.count('threadChanges'), 1);
      expect(await h.replyTexts('r1', parent.id), [
        'o0 po edycji',
        'o2',
        'nowa',
      ]);
    },
  );

  test('przerwa w połączeniu: otwarty wątek uzupełniany ponownie', () async {
    final parent = await setUpThread(replies: 3);
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    h.realtime.disconnect();
    final replies = h.server.threadReplies(parent.id);
    h.server.remove(replies[2].id);
    h.server.post('r1', 'w przerwie', threadId: parent.id);
    await h.idle();
    expect(await h.replyTexts('r1', parent.id), range(0, 2));
    h.realtime.connect();
    await h.idle();
    expect(await h.replyTexts('r1', parent.id), ['o0', 'o1', 'w przerwie']);
    expect(h.server.count('threadChanges'), 1);
  });

  test('pierwsze otwarcie usuwa z zakresu strony odpowiedzi, których '
      'już nie ma', () async {
    final parent = await setUpThread(replies: 3);
    final ghost = h.server.post('r1', 'duch', threadId: parent.id);
    await h.idle();
    // Usunięta bez śladu (np. `_hidden`), gdy nikt nie słuchał.
    h.server.messages.remove(ghost.id);
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    expect(await h.local(ghost.id), isNull);
    expect(await h.replyTexts('r1', parent.id), range(0, 2));
  });

  test('nowa odpowiedź zmienia tcount rodzica na osi pokoju', () async {
    final parent = await setUpThread(replies: 2);
    expect(
      (await h.timeline('r1'))
          .singleWhere((m) => m.id == parent.id)
          .threadCount,
      2,
    );
    h.server.post('r1', 'trzecia', threadId: parent.id);
    await h.idle();
    final onTimeline = (await h.timeline('r1'))
        .singleWhere((m) => m.id == parent.id);
    expect(onTimeline.threadCount, 3);
    expect(await h.timelineTexts('r1'), ['rodzic']);
  });

  test('wysyłka w wątku: od razu w oknie, potem wersja serwera', () async {
    final parent = await setUpThread(replies: 2);
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    final gate = h.server.gates['sendMessage'] = Future<void>.delayed(
      const Duration(milliseconds: 20),
    );
    final id = await h.messages.send('r1', 'moja', threadId: parent.id);
    var snapshot = await h.thread('r1', parent.id);
    expect(snapshot.replies.last.id, id);
    expect(snapshot.replies.last.delivery, DeliveryStatus.pending);
    await gate;
    await h.idle();
    snapshot = await h.thread('r1', parent.id);
    expect([for (final m in snapshot.replies) m.text], ['o0', 'o1', 'moja']);
    expect(snapshot.replies.last.delivery, DeliveryStatus.sent);
    expect(snapshot.parent!.threadCount, 3);
    // Odpowiedź bez pokazania na kanale nie jest na osi pokoju.
    expect(await h.timelineTexts('r1'), ['rodzic']);
  });

  test('rodzic starszy niż oś: pobrany z serwera tylko dla wątku', () async {
    final parent = await setUpThread(replies: 2);
    for (var i = 0; i < 10; i++) {
      h.server.post('r1', 'po $i');
    }
    h.realtime.disconnect();
    await h.dispose();
    // Nowe konto: oś bez rodzica.
    final server = h.server;
    h = Harness(
      server: server,
      config: const SyncConfig(
        historyPageSize: 5,
        retryDelay: Duration(milliseconds: 5),
        roomWatchWait: Duration(milliseconds: 5),
      ),
    );
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    expect(await h.local(parent.id), isNull);
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    final snapshot = await h.thread('r1', parent.id);
    expect(snapshot.parent!.text, 'rodzic');
    expect([for (final m in snapshot.replies) m.text], ['o0', 'o1']);
    expect(await h.timelineTexts('r1'), [for (var i = 9; i >= 5; i--) 'po $i']);
  });

  test('pobranie pokoju od nowa czyści okna wątków; otwarty ładuje się '
      'ponownie', () async {
    h = Harness(
      config: const SyncConfig(
        historyPageSize: 5,
        syncPageSize: 2,
        maxSyncPages: 2,
        threadPageSize: 4,
        retryDelay: Duration(milliseconds: 5),
        roomWatchWait: Duration(milliseconds: 5),
      ),
    );
    h.server.addRoom('r1');
    final parent = h.server.post('r1', 'rodzic');
    for (var i = 0; i < 3; i++) {
      h.server.post('r1', 'o$i', threadId: parent.id);
    }
    await h.connect();
    await h.messages.openRoom('r1');
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    expect(await h.replyTexts('r1', parent.id), range(0, 2));
    h.realtime.disconnect();
    // Zbyt duża luka: pokój zostanie pobrany od nowa.
    for (var i = 0; i < 10; i++) {
      h.server.post('r1', 'luka $i');
    }
    h.server.post('r1', 'o3', threadId: parent.id);
    final loads = h.server.count('threadMessages');
    h.realtime.connect();
    await h.idle();
    expect(h.server.count('threadMessages'), loads + 1);
    expect(await h.replyTexts('r1', parent.id), range(0, 3));
  });

  test(
    'oznaczenie wątku jako przeczytany: liczniki zgodne z serwerem',
    () async {
      final parent = await setUpThread(replies: 1);
      h.server.updateSubscription(
        'r1',
        (s) => s.copyWith(
          unreadThreads: [parent.id, 'inny'],
          unreadThreadMentions: [parent.id],
          unreadThreadGroupMentions: [parent.id],
        ),
      );
      await h.idle();
      var entry = await h.rooms.watchRoom('r1').first;
      expect(entry!.isThreadUnread(parent.id), isTrue);
      expect(entry.isThreadMentioned(parent.id), isTrue);

      // Bez zdarzenia z serwera: lokalnie od razu.
      h.realtime.disconnect();
      await h.threads.markThreadRead('r1', parent.id);
      entry = await h.rooms.watchRoom('r1').first;
      expect(entry!.subscription.unreadThreads, ['inny']);
      expect(entry.subscription.unreadThreadMentions, isEmpty);
      expect(entry.subscription.unreadThreadGroupMentions, isEmpty);
      expect(h.server.readThreads, [parent.id]);
      h.realtime.connect();
      await h.idle();
      final server = h.server.subs['sub-r1']!;
      entry = await h.rooms.watchRoom('r1').first;
      expect(entry!.subscription, server);
    },
  );

  test('obserwowanie: lokalnie od razu, potem wersja serwera', () async {
    final parent = await setUpThread(replies: 1);
    expect(
      (await h.local(parent.id))!.threadParticipants,
      isNot(contains(testMe.id)),
    );
    h.realtime.disconnect();
    await h.threads.setFollowing(parent.id, following: true);
    expect((await h.local(parent.id))!.threadParticipants, contains(testMe.id));
    await h.threads.setFollowing(parent.id, following: false);
    expect(
      (await h.local(parent.id))!.threadParticipants,
      isNot(contains(testMe.id)),
    );
    h.realtime.connect();
    await h.idle();
    expect(await h.local(parent.id), h.server.messages[parent.id]);
  });

  test(
    'usunięty rodzic wątku zostaje jako „usunięta”, z odpowiedziami',
    () async {
      final parent = await setUpThread(replies: 2);
      await h.threads.openThread('r1', parent.id);
      await h.idle();
      h.realtime.disconnect();
      await h.messages.delete(parent.id);
      final local = (await h.local(parent.id))!;
      expect(local.systemType, 'rm');
      expect(local.text, isEmpty);
      expect(await h.timelineTexts('r1'), ['']);
      expect(await h.replyTexts('r1', parent.id), ['o0', 'o1']);
      h.realtime.connect();
      await h.idle();
      expect(await h.local(parent.id), h.server.messages[parent.id]);
    },
  );

  test('usunięta zwykła wiadomość znika od razu', () async {
    final parent = await setUpThread(replies: 0);
    h.realtime.disconnect();
    await h.messages.delete(parent.id);
    expect(await h.local(parent.id), isNull);
  });

  test('zamknięcie wątku zamyka pokój, który otworzył', () async {
    final parent = await setUpThread(replies: 1);
    await h.messages.closeRoom('r1');
    await h.idle();
    expect(h.realtime.watched, isEmpty);
    await h.threads.openThread('r1', parent.id);
    await h.threads.openThread('r1', parent.id);
    expect(h.realtime.watched, {'r1': 1});
    await h.threads.closeThread('r1', parent.id);
    expect(h.realtime.watched, {'r1': 1});
    await h.threads.closeThread('r1', parent.id);
    expect(h.realtime.watched, isEmpty);
  });

  test('pokój pobrany od nowa zapomina okna zamkniętych wątków: odpowiedź usunięta '
      'w przerwie nie zostaje (ziarno 2908)', () async {
    h = Harness(
      config: const SyncConfig(
        historyPageSize: 5,
        threadPageSize: 4,
        retryDelay: Duration(milliseconds: 5),
        roomWatchWait: Duration(milliseconds: 5),
      ),
    );
    h.server.addRoom('r1');
    final parent = h.server.post('r1', 'rodzic');
    final reply = h.server.post('r1', 'o0', threadId: parent.id);
    // Rodzic usunięty zbiorczo (bez śladu `rm`): oś pokoju jest pusta, więc pokój nie ma
    // znaczników zmian i każde uzupełnienie pobiera najnowszą stronę.
    h.server.removeMany('r1', [parent.id]);
    await h.connect();
    await h.messages.openRoom('r1');
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    expect(await h.local(reply.id), isNotNull);
    await h.threads.closeThread('r1', parent.id);

    // Usunięcie w przerwie połączenia: zdarzenie przepada.
    h.realtime.disconnect();
    h.server.remove(reply.id);
    h.realtime.connect();
    await h.idle();

    expect(await h.local(reply.id), isNull);
    // Ponowne otwarcie pobiera wątek od nowa.
    final loads = h.server.count('threadMessages');
    await h.threads.openThread('r1', parent.id);
    await h.idle();
    expect(h.server.count('threadMessages'), loads + 1);
  });
}
