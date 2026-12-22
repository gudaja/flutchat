import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Losowa historia na serwerze w pamięci: wysyłki, edycje, usunięcia (także zbiorcze z jednym
/// `_deletedAt` ponad stronę), reakcje, zerwania, opóźniony start obserwacji pokoju, duplikaty,
/// przestawione i spóźnione zdarzenia oraz błędy REST. Po uzupełnieniu baza ma być równa
/// stanowi serwera. Gdy na końcu połączenie trwa, nie jest zrywane: wtedy pokój, którego
/// obserwacja ruszyła późno, musi się uzupełnić bez pomocy ponownego połączenia.
void main() {
  for (var seed = 1; seed <= 200; seed++) {
    test(
      'ziarno $seed: po uzupełnieniu baza równa serwerowi',
      () => _Scenario(seed).run(),
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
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
    if (roll < 0.30 || live.isEmpty) {
      server.post(room(), 'inny ${server.clock}');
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

  Future<void> clientAction() async {
    final roll = random.nextDouble();
    try {
      if (roll < 0.35) {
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
      final onServer = {for (final m in server.roomMessages(rid)) m.id: m};
      expect(sent.keys.toSet(), onServer.keys.toSet(), reason: 'pokój $rid');
      for (final id in onServer.keys) {
        expect(sent[id], onServer[id], reason: 'wiadomość $id');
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
