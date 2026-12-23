import 'dart:io';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Losowa historia na serwerze w pamięci: wysyłki (także odpowiedzi w wątkach, część
/// pokazana na kanale), edycje, usunięcia (także zbiorcze z jednym `_deletedAt` ponad stronę),
/// reakcje, otwieranie wątków i starsze strony odpowiedzi, zerwania, opóźniony start obserwacji pokoju, duplikaty,
/// przestawione i spóźnione zdarzenia oraz błędy REST. Po uzupełnieniu baza ma być równa
/// stanowi serwera: oś pokoju bez luk, każdy wątek po otwarciu i doczytaniu równy odpowiedziom
/// na serwerze, a każda zapisana wiadomość równa wersji z serwera. Gdy na końcu połączenie trwa, nie jest zrywane: wtedy pokój, którego
/// obserwacja ruszyła późno, musi się uzupełnić bez pomocy ponownego połączenia.
///
/// Zakres ziaren: zmienna środowiskowa `RC_SEEDS`, np. `RC_SEEDS=1-3000` (domyślnie `1-200`).
void main() {
  final (first, last) = _seedRange(Platform.environment['RC_SEEDS'] ?? '1-200');
  for (var seed = first; seed <= last; seed++) {
    test(
      'ziarno $seed: po uzupełnieniu baza równa serwerowi',
      () => _Scenario(seed).run(),
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}

(int, int) _seedRange(String spec) {
  final parts = spec.split('-');
  final first = int.parse(parts.first.trim());
  return (first, parts.length > 1 ? int.parse(parts[1].trim()) : first);
}

const _rooms = ['a', 'b'];
const _steps = 400;

class _Scenario {
  _Scenario(int seed) : random = Random(seed) {
    // Id z ziarna i ponowienia bez zegara: dane ziarno zawsze daje ten sam przebieg.
    final ids = Random(seed + 1);
    h = Harness(
      config: const SyncConfig(
        syncPageSize: 4,
        historyPageSize: 6,
        maxSyncPages: 6,
        threadPageSize: 3,
        threadPageOverlap: 1,
        retryDelay: Duration.zero,
        roomWatchWait: Duration.zero,
      ),
      newId: () => [
        for (var i = 0; i < 17; i++)
          'abcdefghijkmnopqrstuvwxyz'[ids.nextInt(25)],
      ].join(),
    );
    addTearDown(h.dispose);
  }

  final Random random;
  late final Harness h;
  final open = <String>{};

  /// Otwarte wątki: id rodzica → pokój.
  final threads = <String, String>{};

  FakeServer get server => h.server;
  FakeRealtime get realtime => h.realtime;

  bool chance(double p) => random.nextDouble() < p;

  T pick<T>(List<T> items) => items[random.nextInt(items.length)];

  String room() => pick(_rooms);

  /// Zmiana na serwerze wykonana przez kogoś innego.
  void mutate() {
    server.step = random.nextInt(3); // zero daje identyczne czasy
    final live = server.messages.values.toList();
    final roll = random.nextDouble();
    final parents = [
      for (final m in live)
        if (m.threadId == null) m,
    ];
    if (roll < 0.22 || live.isEmpty) {
      server.post(room(), 'inny ${server.clock}');
    } else if (roll < 0.30 && parents.isNotEmpty) {
      final parent = pick(parents);
      server.post(
        parent.rid,
        'w wątku ${server.clock}',
        threadId: parent.id,
        showInChannel: chance(0.2),
      );
    } else if (roll < 0.35) {
      // Moja wiadomość z innego urządzenia: dociera też z nieobserwowanego pokoju.
      server.post(room(), 'ja gdzie indziej ${server.clock}', author: meRef);
    } else if (roll < 0.55) {
      server.edit(pick(live).id, 'edycja ${server.clock}');
    } else if (roll < 0.70) {
      server.remove(pick(live).id);
    } else if (roll < 0.82) {
      server.toggleReactionOnServer(pick(live).id, ':tada:', 'inny');
    } else if (roll < 0.94) {
      server.updateSubscription(
        room(),
        (s) => s.copyWith(unread: s.unread + 1, alert: true),
      );
    } else {
      final rid = room();
      final inRoom = server.roomMessages(rid)..shuffle(random);
      // Jak `rooms.cleanHistory`: jeden `_deletedAt` dla więcej wiadomości, niż mieści strona.
      final sameTime = chance(0.5);
      server.removeMany(
        rid,
        [for (final m in inRoom.take(sameTime ? 6 : 3)) m.id],
        withIds: chance(0.6),
        sameTime: sameTime,
      );
    }
  }

  void injectFailure() {
    const methods = [
      'subscriptions',
      'rooms',
      'history',
      'updatedMessages',
      'deletedMessages',
      'sendMessage',
      'message',
      'updateMessage',
      'deleteMessage',
      'react',
      'markRead',
      'threadMessages',
      'threadChanges',
      'readThread',
    ];
    server.fail(
      pick(methods),
      const RcNetworkException('zerwane żądanie'),
      afterApply: chance(0.5),
    );
  }

  Future<List<Message>> localSent() async => [
    for (final rid in _rooms)
      for (final m in await h.stored(rid))
        if (m.delivery == DeliveryStatus.sent) m,
  ];

  Future<void> threadAction() async {
    final parents = [
      for (final m in await localSent())
        if (m.threadId == null) m,
    ];
    final roll = random.nextDouble();
    if (roll < 0.35) {
      if (parents.isNotEmpty) {
        final parent = pick(parents);
        await h.messages.send(
          parent.rid,
          'ja w wątku ${server.clock}',
          threadId: parent.id,
          showInChannel: chance(0.2),
        );
      }
    } else if (roll < 0.65) {
      final opened = threads.keys.toList();
      if (opened.isNotEmpty && chance(0.5)) {
        final id = pick(opened);
        await h.threads.closeThread(threads.remove(id)!, id);
      } else if (parents.isNotEmpty) {
        final parent = pick(parents);
        if (!threads.containsKey(parent.id)) {
          threads[parent.id] = parent.rid;
          await h.threads.openThread(parent.rid, parent.id);
        }
      }
    } else if (roll < 0.90) {
      if (threads.isNotEmpty) {
        final id = pick(threads.keys.toList());
        await h.threads.loadOlderReplies(threads[id]!, id);
      }
    } else if (parents.isNotEmpty) {
      final parent = pick(parents);
      await h.threads.markThreadRead(parent.rid, parent.id);
    }
  }

  Future<void> clientAction() async {
    final roll = random.nextDouble();
    try {
      if (chance(0.2)) {
        await threadAction();
      } else if (roll < 0.35) {
        await h.messages.send(room(), 'ja ${server.clock}');
      } else if (roll < 0.50) {
        final sent = await localSent();
        if (sent.isNotEmpty) {
          await h.messages.edit(pick(sent).id, 'moja edycja ${server.clock}');
        }
      } else if (roll < 0.58) {
        final sent = await localSent();
        if (sent.isNotEmpty) {
          await h.messages.delete(pick(sent).id);
        }
      } else if (roll < 0.70) {
        final sent = await localSent();
        if (sent.isNotEmpty) {
          await h.messages.toggleReaction(
            pick(sent).id,
            pick(['tada', ':+1:']),
          );
        }
      } else if (roll < 0.78) {
        final failed = [
          for (final rid in _rooms)
            for (final m in await h.stored(rid))
              if (m.delivery == DeliveryStatus.failed) m,
        ];
        if (failed.isNotEmpty) {
          final message = pick(failed);
          if (chance(0.8)) {
            await h.messages.retry(message.id);
          } else {
            await h.messages.discard(message.id);
          }
        }
      } else if (roll < 0.86) {
        await h.messages.loadOlder(room());
      } else if (roll < 0.92) {
        await h.rooms.markRead(room());
      } else {
        if (open.remove('b')) {
          await h.messages.closeRoom('b');
        } else {
          open.add('b');
          // Subskrypcje pokoju ruszają później (np. limit serwera).
          realtime.delayWatch = chance(0.5);
          await h.messages.openRoom('b');
        }
      }
    } on RcException {
      // Odmowa albo błąd sieci: stan lokalny ma zostać bez zmian.
    }
  }

  Future<void> pump() async {
    for (var i = random.nextInt(6); i > 0; i--) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> run() async {
    for (final rid in _rooms) {
      server.addRoom(rid);
    }
    for (var i = 0; i < 20; i++) {
      server.post(room(), 'początek $i');
    }
    realtime.queueing = true;
    server.during = (_) {
      // Obsługa żądania trwa co najmniej 1 ms zegara serwera. Bez tego zmiana po pobraniu
      // pokoju od nowa mogłaby dostać ms grupy, którą próg synchronizacji już pominął.
      server.clock++;
      if (chance(0.15)) {
        mutate();
      }
    };

    await h.account.start();
    realtime.connect();
    open.add('a');
    await h.messages.openRoom('a');

    for (var step = 0; step < _steps; step++) {
      final roll = random.nextDouble();
      if (roll < 0.30) {
        mutate();
      } else if (roll < 0.55) {
        await clientAction();
      } else if (roll < 0.72) {
        realtime.flush(random: random, duplicates: 0.3);
      } else if (roll < 0.75) {
        // Spóźnione powtórzenie dawnego zdarzenia.
        if (realtime.delivered.isNotEmpty) {
          realtime.emit(pick(realtime.delivered));
        }
      } else if (roll < 0.79) {
        realtime.startWatches();
      } else if (roll < 0.86) {
        if (realtime.status == RealtimeStatus.connected) {
          realtime.disconnect();
        } else {
          realtime.connect();
        }
      } else if (roll < 0.93) {
        injectFailure();
      } else {
        await h.idle();
      }
      await pump();
    }

    // Uzupełnienie: koniec błędów i zmian, oba pokoje otwarte, ponowne połączenie.
    server.during = null;
    server.failures.clear();
    await h.idle();
    for (final rid in _rooms) {
      if (open.add(rid)) {
        await h.messages.openRoom(rid);
      }
    }
    if (realtime.status != RealtimeStatus.connected) {
      realtime.connect();
    }
    await h.idle();
    // Bez zmian na serwerze od teraz: spóźniony start niczego już nie dokłada sam z siebie.
    realtime.startWatches();
    await h.idle();
    realtime.flush(random: random, duplicates: 0.5);
    for (var i = 0; i < 20 && realtime.delivered.isNotEmpty; i++) {
      realtime.emit(pick(realtime.delivered));
    }
    await h.idle();
    for (final rid in _rooms) {
      while (await h.messages.loadOlder(rid)) {}
    }
    // Wszystkie wątki z rodzicem na serwerze, doczytane do początku.
    for (final m in server.messages.values.toList()) {
      final threadId = m.threadId;
      if (threadId != null &&
          server.messages.containsKey(threadId) &&
          !threads.containsKey(threadId)) {
        threads[threadId] = m.rid;
        await h.threads.openThread(m.rid, threadId);
      }
    }
    await h.idle();
    for (final MapEntry(key: id, value: rid) in threads.entries) {
      while (await h.threads.loadOlderReplies(rid, id)) {}
    }
    await h.idle();

    await _expectEqualToServer();
    expect(h.errors, isEmpty);
  }

  Future<void> _expectEqualToServer() async {
    for (final rid in _rooms) {
      final stored = await h.stored(rid);
      final sent = {
        for (final m in stored)
          if (m.delivery == DeliveryStatus.sent) m.id: m,
      };
      // Odpowiedzi w wątku bez rodzica (usuniętego zbiorczo) nie muszą być lokalnie, ale te,
      // które są, mają być aktualne.
      final orphans = {
        for (final m in server.roomMessages(rid))
          if (m.threadId != null &&
              !m.showInChannel &&
              !server.messages.containsKey(m.threadId))
            m.id,
      };
      final onServer = {for (final m in server.roomMessages(rid)) m.id: m};
      expect(
        sent.keys.toSet().difference(orphans),
        onServer.keys.toSet().difference(orphans),
        reason: 'pokój $rid',
      );
      for (final id in sent.keys) {
        expect(sent[id], onServer[id], reason: 'wiadomość $id');
      }

      // Oś równa osi serwera, wątki równe odpowiedziom na serwerze.
      expect(
        {
          for (final m in await h.timeline(rid))
            if (m.delivery == DeliveryStatus.sent) m.id,
        },
        {for (final m in server.timelineMessages(rid)) m.id},
        reason: 'oś $rid',
      );
      for (final MapEntry(key: id, value: threadRid) in threads.entries) {
        if (threadRid != rid) {
          continue;
        }
        final snapshot = await h.thread(rid, id);
        expect(snapshot.hasOlder, isFalse, reason: 'wątek $id');
        expect(
          [
            for (final m in snapshot.replies)
              if (m.delivery == DeliveryStatus.sent) m.id,
          ],
          [for (final m in server.threadReplies(id)) m.id],
          reason: 'wątek $id',
        );
      }
      // Niewysłane zostają tylko jako nieudane i nie ma ich na serwerze. Mogą być w koszu:
      // wiadomość doszła, odpowiedź i sprawdzenie się nie udały, a usunięto ją przed znacznikiem.
      for (final m in stored) {
        if (m.delivery != DeliveryStatus.sent) {
          expect(m.delivery, DeliveryStatus.failed);
          expect(server.messages.containsKey(m.id), isFalse);
        }
      }

      // Oś pokoju: po czasie, a przy równym po `_id`, od najnowszej.
      final timeline = await h.timeline(rid);
      final expected = [...timeline]
        ..sort((a, b) {
          final byTs = b.ts.compareTo(a.ts);
          return byTs != 0 ? byTs : b.id.compareTo(a.id);
        });
      expect(timeline.map((m) => m.id), expected.map((m) => m.id));

      final entry = await h.rooms.watchRoom(rid).first;
      final subscription = server.subs.values.firstWhere((s) => s.rid == rid);
      expect(entry!.subscription, subscription, reason: 'subskrypcja $rid');
      expect(entry.room, server.roomStore[rid], reason: 'pokój $rid');
    }
    expect(server.count('sendMessage'), greaterThan(10));
  }
}
