import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart' show SyncConfig;
import 'package:test/test.dart';

import 'support/harness.dart';

void main() {
  late Harness h;

  setUp(() async {
    h = Harness();
    h.server
      ..addRoom('r1')
      ..addRoom('r2');
    await h.connect();
    await h.messages.openRoom('r1');
  });

  tearDown(() async {
    expect(h.errors, isEmpty);
    await h.dispose();
  });

  Message msg(String id, int ts, {String rid = 'r1', String? threadId}) =>
      Message(
        id: id,
        rid: rid,
        text: id,
        ts: ms(ts),
        updatedAt: ms(ts),
        author: other,
        threadId: threadId,
      );

  group('oś pokoju', () {
    test('od najnowszej po czasie, a przy równym po _id', () async {
      for (final m in [
        msg('b', 200),
        msg('c', 200),
        msg('a', 300),
        msg('d', 100),
        msg('a0', 200),
      ]) {
        h.realtime.emit(MessageChanged(m));
      }
      await h.idle();
      expect(await h.timelineTexts('r1'), ['a', 'c', 'b', 'a0', 'd']);
    });

    test(
      'odpowiedzi w wątku tylko w wątku, chyba że pokazane na kanale',
      () async {
        h.realtime
          ..emit(MessageChanged(msg('root', 100)))
          ..emit(MessageChanged(msg('reply', 200, threadId: 'root')))
          ..emit(
            MessageChanged(
              msg('shown', 150, threadId: 'root').copyWith(showInChannel: true),
            ),
          );
        await h.idle();
        expect(await h.timelineTexts('r1'), ['shown', 'root']);
        final thread = await h.messages.watchThread('r1', 'root').first;
        expect(thread.map((m) => m.id), ['root', 'shown', 'reply']);
      },
    );

    test('zdarzenie innego pokoju nie odświeża osi otwartego', () async {
      final recorder = Recorder(h.messages.watchTimeline('r1'));
      await h.idle();
      expect(recorder.values, hasLength(1));

      h.realtime.emit(MessageChanged(msg('w-r2', 100, rid: 'r2')));
      await h.idle();
      await pumpEventQueue();
      expect(recorder.values, hasLength(1));

      // Duplikat tej samej wersji też niczego nie odświeża.
      h.realtime.emit(MessageChanged(msg('w-r1', 100)));
      await h.idle();
      h.realtime.emit(MessageChanged(msg('w-r1', 100)));
      await h.idle();
      await pumpEventQueue();
      expect(recorder.values, hasLength(2));
      expect(recorder.values.last.single.id, 'w-r1');
      await recorder.cancel();
    });
  });

  group('wysyłka', () {
    test('od razu wysyłana, potem wersja serwera', () async {
      final gate = Completer<void>();
      h.server.gates['sendMessage'] = gate.future;
      final id = await h.messages.send('r1', 'cześć');
      final pending = (await h.timeline('r1')).single;
      expect(pending.id, id);
      expect(pending.delivery, DeliveryStatus.pending);
      expect(pending.author.id, testMe.id);
      expect(pending.updatedAt, isNull);

      gate.complete();
      await h.idle();
      final sent = (await h.timeline('r1')).single;
      expect(sent.delivery, DeliveryStatus.sent);
      expect(sent, h.server.messages[id]);
    });

    test('zdarzenie przed odpowiedzią REST', () async {
      final gate = Completer<void>();
      h.server.responseGates['sendMessage'] = gate.future;
      final id = await h.messages.send('r1', 'najpierw zdarzenie');
      await pumpEventQueue();
      expect(h.server.messages, contains(id));
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);

      // Zanim przyjdzie odpowiedź, ktoś już zmienił wiadomość: odpowiedź jej nie cofa.
      h.server.toggleReactionOnServer(id, ':tada:', 'inny');
      await pumpEventQueue();
      gate.complete();
      await h.idle();
      final stored = await h.stored('r1');
      expect(stored.single, h.server.messages[id]);
      expect(stored.single.reactions, contains(':tada:'));
    });

    test('odpowiedź REST przed zdarzeniem', () async {
      h.realtime.queueing = true;
      final id = await h.messages.send('r1', 'najpierw REST');
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      h.realtime.flush();
      h.realtime.emit(MessageChanged(h.server.messages[id]!));
      await h.idle();
      final stored = await h.stored('r1');
      expect(stored.single, h.server.messages[id]);
    });

    test('wysyłki w jednym pokoju idą po kolei', () async {
      final gate = Completer<void>();
      h.server.gates['sendMessage'] = gate.future;
      final first = await h.messages.send('r1', 'pierwsza');
      final second = await h.messages.send('r1', 'druga');
      await pumpEventQueue(times: 30);
      expect(h.server.count('sendMessage'), 1);
      gate.complete();
      await h.idle();
      expect(h.server.calls.where((c) => c.startsWith('sendMessage')), [
        'sendMessage r1 pierwsza',
        'sendMessage r1 druga',
      ]);
      expect(
        h.server.messages[first]!.ts.isBefore(h.server.messages[second]!.ts),
        isTrue,
      );
      expect(await h.timelineTexts('r1'), ['druga', 'pierwsza']);
    });

    test('błąd sieci po zapisie na serwerze: sprawdzenie i wysłana', () async {
      h.server.fail(
        'sendMessage',
        const RcNetworkException('timeout'),
        afterApply: true,
      );
      final id = await h.messages.send('r1', 'doszła');
      await h.idle();
      expect(h.server.calls, contains('message $id'));
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
    });

    test('bez sieci czeka w kolejce i idzie po połączeniu', () async {
      h.realtime.disconnect();
      h.server.fail('sendMessage', const RcNetworkException('offline'));
      final id = await h.messages.send('r1', 'bez sieci');
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.waiting);
      expect(h.server.messages, isNot(contains(id)));

      h.realtime.connect();
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      expect(h.server.messages[id]!.text, 'bez sieci');
      expect(h.server.count('sendMessage'), 2);
    });

    test('serwer milczy po wysłaniu: sprawdzenie połączenia, raz', () async {
      final quiet = Harness(
        config: const SyncConfig(sendProbeDelay: Duration(milliseconds: 30)),
      );
      addTearDown(quiet.dispose);
      quiet.server.addRoom('r1');
      await quiet.connect();
      Iterable<String> probes() =>
          quiet.realtime.calls.where((c) => c == 'reconnectNow');

      await quiet.messages.send('r1', 'szybka');
      await quiet.idle();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(probes(), isEmpty);

      final answer = Completer<void>();
      quiet.server.gates['sendMessage'] = answer.future;
      final id = await quiet.messages.send('r1', 'bez odpowiedzi');
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(probes(), hasLength(1));
      answer.complete();
      await quiet.idle();
      expect((await quiet.local(id))!.delivery, DeliveryStatus.sent);
      expect(probes(), hasLength(1));
    });

    test('kolejka idzie po kolei, nowa nie wyprzedza czekających', () async {
      h.realtime.disconnect();
      h.server
        ..fail('sendMessage', const RcNetworkException('offline'))
        ..fail('sendMessage', const RcNetworkException('offline'));
      await h.messages.send('r1', 'pierwsza');
      await h.messages.send('r1', 'druga');
      await h.idle();
      // Sieć wróciła, połączenie na żywo jeszcze nie: trzecia czeka za starszymi.
      final third = await h.messages.send('r1', 'trzecia');
      await h.idle();
      expect((await h.local(third))!.delivery, DeliveryStatus.waiting);
      expect(h.server.messages, isEmpty);

      h.realtime.connect();
      await h.idle();
      expect(
        [for (final m in h.server.messages.values) m.text],
        ['pierwsza', 'druga', 'trzecia'],
      );
      expect(await h.timelineTexts('r1'), ['trzecia', 'druga', 'pierwsza']);
      expect([
        for (final m in await h.timeline('r1')) m.delivery,
      ], everyElement(DeliveryStatus.sent));
    });

    test('odpowiedź zginęła w sieci, a serwer zapisał: bez dubla', () async {
      h.realtime.disconnect();
      h.server
        ..fail(
          'sendMessage',
          const RcNetworkException('zerwane'),
          afterApply: true,
        )
        ..fail('message', const RcNetworkException('offline'));
      final id = await h.messages.send('r1', 'raz');
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.waiting);

      h.realtime.connect();
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      expect(
        h.server.messages.values.where((m) => m.text == 'raz'),
        hasLength(1),
      );
    });

    test('REST zawodzi przy działającym połączeniu: ponowienie', () async {
      h.server.fail('sendMessage', const RcNetworkException('timeout'));
      final id = await h.messages.send('r1', 'za chwilę');
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      expect(h.server.count('sendMessage'), 2);
    });

    test('błąd serwera 5xx: czeka; odmowa 4xx: nieudana od razu', () async {
      h.realtime.disconnect();
      h.server.fail(
        'sendMessage',
        const RcApiException('awaria', statusCode: 502),
      );
      final waiting = await h.messages.send('r1', 'po awarii');
      await h.idle();
      expect((await h.local(waiting))!.delivery, DeliveryStatus.waiting);
      h.realtime.connect();
      await h.idle();
      expect((await h.local(waiting))!.delivery, DeliveryStatus.sent);

      h.server.fail(
        'sendMessage',
        const RcApiException(
          'nie wolno',
          code: 'error-action-not-allowed',
          statusCode: 400,
        ),
      );
      final refused = await h.messages.send('r1', 'odmowa');
      await h.idle();
      expect((await h.local(refused))!.delivery, DeliveryStatus.failed);
    });

    test('czekająca można usunąć z urządzenia', () async {
      h.realtime.disconnect();
      h.server.fail('sendMessage', const RcNetworkException('offline'));
      final id = await h.messages.send('r1', 'jednak nie');
      await h.idle();
      await h.messages.discard(id);
      h.realtime.connect();
      await h.idle();
      expect(await h.timeline('r1'), isEmpty);
      expect(h.server.messages, isEmpty);
    });

    test('nieudana: retry wysyła', () async {
      h.server.fail(
        'sendMessage',
        const RcApiException('chwilowo nie', code: 'error-not-allowed'),
      );
      final id = await h.messages.send('r1', 'nie doszła');
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.failed);

      await h.messages.retry(id);
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      expect(h.server.messages[id]!.text, 'nie doszła');
    });

    test('odrzucona wysyłka jest nieudana, discard ją usuwa', () async {
      h.server.fail(
        'sendMessage',
        const RcApiException('za długa', code: 'error-message-size-exceeded'),
      );
      final id = await h.messages.send('r1', 'x' * 10);
      await h.idle();
      expect((await h.local(id))!.delivery, DeliveryStatus.failed);
      await h.messages.discard(id);
      expect(await h.timeline('r1'), isEmpty);
    });

    test('w wątku z pokazaniem na kanale', () async {
      final root = h.server.post('r1', 'wątek');
      await h.idle();
      await h.messages.send(
        'r1',
        'odpowiedź',
        threadId: root.id,
        showInChannel: true,
      );
      await h.idle();
      final reply = (await h.timeline('r1')).first;
      expect(reply.threadId, root.id);
      expect(h.server.messages[reply.id]!.threadId, root.id);
    });
  });

  group('po restarcie aplikacji', () {
    late File file;

    setUp(() async {
      // Druga instancja `RcDatabase` jest tu zamierzona: osobny plik, osobny executor.
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final dir = await Directory.systemTemp.createTemp('rc_data_test');
      addTearDown(() => dir.delete(recursive: true));
      file = File('${dir.path}/konto.sqlite');
    });

    /// Wiadomość w locie i druga czekająca na sieć w zamkniętej aplikacji.
    Future<(String, String)> leaveUnsent() async {
      final first = Harness(executor: NativeDatabase(file));
      first.server.addRoom('r1');
      await first.connect();
      first.realtime.disconnect();
      first.server.fail('sendMessage', const RcNetworkException('offline'));
      final waiting = await first.messages.send('r1', 'czeka');
      await first.idle();
      expect((await first.local(waiting))!.delivery, DeliveryStatus.waiting);
      first.realtime.connect();
      first.server.gates['sendMessage'] = Completer<void>().future;
      final flying = await first.messages.send('r1', 'w locie');
      await pumpEventQueue();
      expect((await first.local(flying))!.delivery, DeliveryStatus.pending);
      await first.account.stop();
      await first.dispose();
      return (waiting, flying);
    }

    test('niewysłane wracają do kolejki i idą po połączeniu', () async {
      final (waiting, flying) = await leaveUnsent();
      final second = Harness(executor: NativeDatabase(file));
      second.server.addRoom('r1');
      final restored = await second.messages.watchTimeline('r1').first;
      expect(
        {for (final m in restored) m.id: m.delivery},
        {waiting: DeliveryStatus.waiting, flying: DeliveryStatus.waiting},
      );
      await second.connect();
      expect(
        [for (final m in second.server.messages.values) m.text],
        ['czeka', 'w locie'],
      );
      expect(second.errors, isEmpty);
      await second.dispose();
    });

    test('starsze niż limit kolejki stają się nieudane', () async {
      await leaveUnsent();
      final second = Harness(
        executor: NativeDatabase(file),
        config: const SyncConfig(sendQueueMaxAge: Duration.zero),
      );
      second.server.addRoom('r1');
      final restored = await second.messages.watchTimeline('r1').first;
      expect([
        for (final m in restored) m.delivery,
      ], everyElement(DeliveryStatus.failed));
      await second.connect();
      expect(second.server.count('sendMessage'), 0);
      await second.dispose();
    });
  });

  test('w kolejce dłużej niż limit: po połączeniu nieudana', () async {
    final h = Harness(
      config: const SyncConfig(
        sendQueueMaxAge: Duration(milliseconds: 1),
        retryDelay: Duration(milliseconds: 5),
      ),
    );
    addTearDown(h.dispose);
    h.server.addRoom('r1');
    await h.connect();
    h.realtime.disconnect();
    h.server.fail('sendMessage', const RcNetworkException('offline'));
    final id = await h.messages.send('r1', 'za późno');
    await h.idle();
    expect((await h.local(id))!.delivery, DeliveryStatus.waiting);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    h.realtime.connect();
    await h.idle();
    expect((await h.local(id))!.delivery, DeliveryStatus.failed);
    expect(h.server.count('sendMessage'), 1);
  });

  group('edycja, usunięcie, reakcja', () {
    late Message message;

    setUp(() async {
      message = h.server.post('r1', 'oryginał', author: meRef);
      await h.idle();
    });

    test('odmowa serwera: bez zmian lokalnych', () async {
      h.server
        ..fail(
          'updateMessage',
          const RcApiException('nie', code: 'error-action-not-allowed'),
        )
        ..fail('deleteMessage', const RcForbiddenException('nie'))
        ..fail('react', const RcForbiddenException('Invalid emoji'));
      final before = await h.stored('r1');

      await expectLater(
        h.messages.edit(message.id, 'zmiana'),
        throwsA(isA<RcApiException>()),
      );
      await expectLater(
        h.messages.delete(message.id),
        throwsA(isA<RcForbiddenException>()),
      );
      await expectLater(
        h.messages.toggleReaction(message.id, 'tada'),
        throwsA(isA<RcForbiddenException>()),
      );
      await h.idle();
      expect(await h.stored('r1'), before);
      expect(await h.db.select(h.db.tombstones).get(), isEmpty);
    });

    test('zgoda serwera: zmiany widać od razu', () async {
      h.realtime.queueing =
          true; // bez zdarzeń: zmiany pochodzą z odpowiedzi REST
      await h.messages.edit(message.id, 'po edycji');
      expect((await h.local(message.id))!.text, 'po edycji');

      await h.messages.toggleReaction(message.id, 'tada');
      expect((await h.local(message.id))!.reactions[':tada:']!.usernames, [
        testMe.username,
      ]);
      expect(h.server.calls, contains('react ${message.id} :tada: true'));
      await h.messages.toggleReaction(message.id, ':tada:');
      expect((await h.local(message.id))!.reactions, isEmpty);
      expect(h.server.calls, contains('react ${message.id} :tada: false'));

      await h.messages.delete(message.id);
      expect(await h.timeline('r1'), isEmpty);
      // Spóźnione zdarzenia z kolejki nie przywracają usuniętej.
      h.realtime.flush();
      await h.idle();
      expect(await h.timeline('r1'), isEmpty);
    });

    test('nieznana albo niewysłana wiadomość: RcException', () async {
      await expectLater(
        h.messages.edit('brak', 'x'),
        throwsA(isA<RcApiException>()),
      );
      h.server.gates['sendMessage'] = Completer<void>().future;
      final id = await h.messages.send('r1', 'czeka');
      await expectLater(
        h.messages.toggleReaction(id, 'tada'),
        throwsA(isA<RcApiException>()),
      );
      await h.account.stop();
    });
  });
}
