import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show QueryExecutor, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:rc_core/rc_core.dart';
import 'package:rc_data/rc_data.dart';
import 'package:test/test.dart';

import 'support/harness.dart';

/// Szyfrowanie end-to-end w synchronizacji, bazie i wysyłce (atrapa szyfrowania
/// [FakeCipher]; prawdziwy klient E2EE w `live_e2e_test.dart`).
void main() {
  late Harness h;
  late FakeCipher cipher;

  Harness harness({
    bool ready = true,
    QueryExecutor? executor,
    SyncConfig config = fastConfig,
  }) {
    final created = Harness(
      executor: executor,
      config: config,
      e2ee: (server) => cipher = FakeCipher(server, ready: ready),
    );
    addTearDown(created.dispose);
    return created;
  }

  /// Treść jawna nie trafiła do serwera: ani w wywołaniach, ani w zapisanych wiadomościach.
  void expectNoPlaintext(FakeServer server, String secret) {
    expect(server.calls.where((c) => c.contains(secret)), isEmpty);
    expect(
      server.messages.values.where((m) => m.text.contains(secret)),
      isEmpty,
    );
  }

  Future<void> settle() async {
    await h.idle();
    await h.account.whenDecrypted();
    await h.idle();
  }

  group('odczyt', () {
    setUp(() async {
      h = harness();
      h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
      cipher.keys['r1'] = 'k1';
    });

    test(
      'historia: odszyfrowana treść, stan E2EE i szyfrogram w bazie',
      () async {
        final secret = h.server.postEncrypted(
          'r1',
          fakeEncrypt('k1', {'msg': 'tajne 1'}),
        );
        h.server.post('r1', 'jawna od bota');
        await h.connect();
        await h.messages.openRoom('r1');
        await settle();
        final timeline = await h.timeline('r1');
        expect(timeline.map((m) => m.text), ['jawna od bota', 'tajne 1']);
        expect(timeline.map((m) => m.e2e), [null, E2eMessageState.encrypted]);
        final stored = (await h.local(secret.id))!;
        expect(stored.e2eContent, secret.e2eContent);
        expect(stored.e2e, E2eMessageState.encrypted);
        expect(h.errors, isEmpty);
      },
    );

    test('bez klucza: nieodszyfrowana z powodem, po kluczu odszyfrowana na tym samym miejscu', () async {
      cipher.keys.clear();
      final first = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {'msg': 'pierwsza'}),
      );
      h.server.post('r1', 'jawna');
      final second = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {'msg': 'druga'}),
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await settle();
      final before = await h.timeline('r1');
      expect(before.map((m) => m.id), [second.id, isNotNull, first.id]);
      expect(before.first.e2e, E2eMessageState.waitingForKey);
      expect(before.first.text, isEmpty);
      expect(before.first.isUndecryptable, isTrue);

      final emitted = Recorder(h.messages.watchTimeline('r1'));
      addTearDown(emitted.cancel);
      cipher.giveKey('r1');
      await settle();
      final after = await h.timeline('r1');
      // Ta sama kolejność i te same czasy: nic nie skacze.
      expect(after.map((m) => m.id), before.map((m) => m.id));
      expect(after.map((m) => m.ts), before.map((m) => m.ts));
      expect(after.map((m) => m.text), ['druga', 'jawna', 'pierwsza']);
      expect(after.first.e2e, E2eMessageState.encrypted);
      for (final list in emitted.values) {
        expect(list, hasLength(3));
      }
      expect(h.errors, isEmpty);
    });

    test(
      'nieodszyfrowane z poprzedniego uruchomienia odszyfrowują się po starcie',
      () async {
        final dir = await Directory.systemTemp.createTemp('rc_data_e2e');
        addTearDown(() => dir.delete(recursive: true));
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        addTearDown(
          () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
        );
        final file = File('${dir.path}/konto.sqlite');
        final first = harness(ready: false, executor: NativeDatabase(file));
        first.server.addRoom(
          'r1',
          type: RoomType.privateGroup,
          encrypted: true,
        );
        final m = first.server.postEncrypted(
          'r1',
          fakeEncrypt('k1', {'msg': 'po restarcie'}),
        );
        await first.connect();
        await first.messages.openRoom('r1');
        await first.idle();
        expect((await first.local(m.id))!.e2e, E2eMessageState.notReady);
        await first.account.stop();
        await first.dispose();

        // Nowe uruchomienie bez sieci: klient E2EE ma już klucze.
        h = harness(executor: NativeDatabase(file));
        cipher.keys['r1'] = 'k1';
        await h.account.start();
        await settle();
        expect((await h.local(m.id))!.text, 'po restarcie');
        // Pola E2EE pokoju i subskrypcji z bazy trafiły do klienta E2EE.
        expect(cipher.rooms['r1']?.encrypted, isTrue);
        expect(cipher.rooms['r1']?.e2eKeyId, 'k1');
        expect(cipher.subscriptions, contains('r1'));
      },
    );

    test(
      'zdarzenie na żywo, wątek, wyślij też na kanał i okno skoku',
      () async {
        final parent = h.server.postEncrypted(
          'r1',
          fakeEncrypt('k1', {'msg': 'rodzic'}),
        );
        await h.connect();
        await h.messages.openRoom('r1');
        await settle();
        h.server.postEncrypted(
          'r1',
          fakeEncrypt('k1', {'msg': 'odpowiedź'}),
          threadId: parent.id,
          showInChannel: true,
        );
        await settle();
        expect(await h.timelineTexts('r1'), ['odpowiedź', 'rodzic']);
        await h.threads.openThread('r1', parent.id);
        await settle();
        final thread = await h.thread('r1', parent.id);
        expect(thread.parent?.text, 'rodzic');
        expect(thread.replies.single.text, 'odpowiedź');

        expect(h.errors, isEmpty);
      },
    );

    test('okno skoku do dalekiej wiadomości jest odszyfrowane', () async {
      h = harness(
        config: const SyncConfig(
          historyPageSize: 5,
          retryDelay: Duration(milliseconds: 5),
          roomWatchWait: Duration(milliseconds: 5),
        ),
      );
      h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
      cipher.keys['r1'] = 'k1';
      final posted = [
        for (var i = 0; i < 30; i++)
          h.server.postEncrypted('r1', fakeEncrypt('k1', {'msg': 'w$i'}, n: i)),
      ];
      await h.connect();
      await h.messages.openRoom('r1');
      await settle();
      final window = await h.operations.openWindow('r1', posted[8].id);
      final snapshot = await window.watch().first;
      expect(snapshot.joined, isFalse);
      expect(snapshot.messages.map((m) => m.text), contains('w8'));
      expect(
        snapshot.messages.map((m) => m.e2e),
        everyElement(E2eMessageState.encrypted),
      );
      await window.close();
      expect(h.errors, isEmpty);
    });

    test('edycja i usunięcie wiadomości szyfrowanej', () async {
      final m = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {'msg': 'przed'}),
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await settle();
      h.server.editEncrypted(m.id, fakeEncrypt('k1', {'msg': 'po'}, n: 7));
      await settle();
      final edited = (await h.local(m.id))!;
      expect(edited.text, 'po');
      expect(edited.isEdited, isTrue);
      h.server.remove(m.id);
      await settle();
      expect(await h.local(m.id), isNull);
    });

    test(
      'reakcja przed startem E2EE nie zasłania odszyfrowanej treści',
      () async {
        final m = h.server.postEncrypted(
          'r1',
          fakeEncrypt('k1', {'msg': 'zostaję'}),
        );
        await h.connect();
        await h.messages.openRoom('r1');
        await settle();
        cipher.ready = false;
        h.server.toggleReactionOnServer(m.id, ':+1:', 'inny');
        await settle();
        final stored = (await h.local(m.id))!;
        expect(stored.text, 'zostaję');
        expect(stored.e2e, E2eMessageState.encrypted);
        expect(stored.reactions, contains(':+1:'));
      },
    );

    test(
      'nowa treść bez klucza zostaje nieodszyfrowana (bez starej treści)',
      () async {
        final m = h.server.postEncrypted(
          'r1',
          fakeEncrypt('k1', {'msg': 'stara'}),
        );
        await h.connect();
        await h.messages.openRoom('r1');
        await settle();
        h.server.editEncrypted(m.id, fakeEncrypt('k2', {'msg': 'nowa'}, n: 3));
        await settle();
        final stored = (await h.local(m.id))!;
        expect(stored.text, isEmpty);
        expect(stored.e2e, E2eMessageState.unknownKey);
        cipher.oldKeys['r1'] = {'k2'};
        cipher.giveKey('r1');
        await settle();
        expect((await h.local(m.id))!.text, 'nowa');
      },
    );

    test(
      'ostatnia wiadomość na liście pokoi, także po otrzymaniu klucza',
      () async {
        cipher.keys.clear();
        h.server.postEncrypted('r1', fakeEncrypt('k1', {'msg': 'podgląd'}));
        await h.connect();
        await settle();
        var entry = (await h.rooms.watchRooms().first).single;
        expect(entry.room?.lastMessage?.e2e, E2eMessageState.waitingForKey);
        expect(entry.room?.lastMessage?.text, isEmpty);
        cipher.giveKey('r1');
        await settle();
        entry = (await h.rooms.watchRooms().first).single;
        expect(entry.room?.lastMessage?.text, 'podgląd');
        expect(entry.room?.lastMessage?.e2e, E2eMessageState.encrypted);
      },
    );

    test('przypięta wiadomość szyfrowana i cytaty', () async {
      final quoting = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {
          'msg': 'zobacz https://chat.example/group/r1?msg=x',
        }),
      );
      final pinned = h.server.messages['pin1'] = Message(
        id: 'pin1',
        rid: 'r1',
        ts: h.server.tick(),
        updatedAt: h.server.tick(),
        author: other,
        systemType: 'message_pinned_e2e',
        attachments: [
          Attachment(
            text: '',
            e2eContent: fakeEncrypt('k1', {'msg': 'przypięta treść'}),
          ),
        ],
      );
      await h.connect();
      await h.messages.openRoom('r1');
      await settle();
      final stored = (await h.local(pinned.id))!;
      expect(stored.attachments.single.text, 'przypięta treść');
      expect(stored.e2e, E2eMessageState.encrypted);
      final withQuote = (await h.local(quoting.id))!;
      expect(cipher.quoted, contains(quoting.id));
      expect(withQuote.attachments.single.isQuote, isTrue);
    });

    test('listy spoza bazy przez messageTransform; zwykłe bez pracy', () async {
      final m = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {'msg': 'na liście'}),
      );
      final plain = [h.server.post('r1', 'zwykła')];
      expect(identical(await h.account.messageTransform(plain), plain), isTrue);
      final listed = await h.account.messageTransform([m, ...plain]);
      expect(listed.map((x) => x.text), ['na liście', 'zwykła']);
      expect(listed.first.e2e, E2eMessageState.encrypted);
      // Ta sama treść drugi raz: z pamięci, bez odszyfrowania.
      final count = cipher.decryptions;
      await h.account.messageTransform([m.copyWith(pinned: true)]);
      expect(cipher.decryptions, count);
    });

    test('prośba o klucz z połączenia trafia do klienta E2EE', () async {
      await h.connect();
      h.realtime.emit(const E2eKeyRequested('r1', 'k1'));
      await settle();
      expect(cipher.keyRequests, [('r1', 'k1')]);
    });

    test('pola E2EE pokoju i subskrypcji w dowolnej kolejności', () async {
      await h.connect();
      h.server.updateSubscription(
        'r1',
        (s) => s.copyWith(
          e2eKey: 'k2KEY',
          oldRoomKeys: [
            {'e2eKeyId': 'k1', 'E2EKey': 'k1KEY'},
          ],
        ),
      );
      await settle();
      h.server.changeRoom('r1', (r) => r.copyWith(e2eKeyId: 'k2'));
      await settle();
      expect(cipher.rooms['r1']?.e2eKeyId, 'k2');
      expect(cipher.subscriptions['r1']?.e2eKey, 'k2KEY');
      expect(cipher.subscriptions['r1']?.oldRoomKeys.single.e2eKeyId, 'k1');
      h.server.kick('r1');
      await settle();
      expect(cipher.rooms, isNot(contains('r1')));
    });
  });

  group('wysyłka', () {
    setUp(() async {
      h = harness();
      h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
      cipher.keys['r1'] = 'k1';
      await h.connect();
      await h.messages.openRoom('r1');
      await settle();
    });

    test('tekst, wątek i wyślij też na kanał idą zaszyfrowane', () async {
      final id = await h.messages.send('r1', 'tajne wysłane');
      await settle();
      final sent = (await h.local(id))!;
      expect(sent.delivery, DeliveryStatus.sent);
      expect(sent.text, 'tajne wysłane');
      expect(sent.e2e, E2eMessageState.encrypted);
      expect(h.server.messages[id]!.systemType, 'e2e');

      final reply = await h.messages.send(
        'r1',
        'tajna odpowiedź',
        threadId: id,
        showInChannel: true,
      );
      await settle();
      final onServer = h.server.messages[reply]!;
      expect(onServer.threadId, id);
      expect(onServer.showInChannel, isTrue);
      expect((await h.local(reply))!.text, 'tajna odpowiedź');
      expectNoPlaintext(h.server, 'tajne');
      expect(h.server.count('sendMessage'), 0);
      expect(h.errors, isEmpty);
    });

    test(
      'bez klucza: czeka z powodem i idzie zaszyfrowana po kluczu',
      () async {
        cipher.keys.clear();
        final id = await h.messages.send('r1', 'tajne czekające');
        final later = await h.messages.send('r1', 'tajne drugie');
        await settle();
        final blocked = (await h.local(id))!;
        expect(blocked.delivery, DeliveryStatus.waiting);
        expect(blocked.sendBlock, E2eSendBlockReason.waitingForKey);
        expect(
          (await h.local(later))!.sendBlock,
          E2eSendBlockReason.waitingForKey,
        );
        expect(h.account.isIdle, isTrue);
        cipher.giveKey('r1');
        await settle();
        expect((await h.local(id))!.delivery, DeliveryStatus.sent);
        expect((await h.local(id))!.sendBlock, isNull);
        expect([
          for (final m in h.server.messages.values) m.id,
        ], containsAllInOrder([id, later]));
        expectNoPlaintext(h.server, 'tajne');
      },
    );

    test('pokój stracił szyfrowanie, gdy wiadomość czekała: nie idzie jawnie bez zgody', () async {
      cipher.keys.clear();
      final id = await h.messages.send('r1', 'tajne w kolejce');
      await settle();
      expect((await h.local(id))!.delivery, DeliveryStatus.waiting);
      h.server.changeRoom('r1', (r) => r.copyWith(encrypted: false));
      await settle();
      final blocked = (await h.local(id))!;
      expect(blocked.delivery, DeliveryStatus.failed);
      expect(blocked.sendBlock, E2eSendBlockReason.encryptionDisabled);
      expectNoPlaintext(h.server, 'tajne');
      // Ponowienie bez zgody: znowu blokada.
      await h.messages.retry(id);
      await settle();
      expect(
        (await h.local(id))!.sendBlock,
        E2eSendBlockReason.encryptionDisabled,
      );
      expectNoPlaintext(h.server, 'tajne');

      await h.account.allowPlaintext('r1');
      await settle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      expect(h.server.messages[id]!.text, 'tajne w kolejce');
      expect(cipher.allowed, ['r1']);
    });

    test(
      'błąd sieci przy wysyłce: sprawdzenie i ponowienie pod tym samym id',
      () async {
        h.server.failures['sendEncrypted'] = [
          (error: const RcNetworkException('zerwane'), afterApply: true),
        ];
        final id = await h.messages.send('r1', 'tajne raz');
        await settle();
        expect((await h.local(id))!.delivery, DeliveryStatus.sent);
        expect(h.server.messages.values.where((m) => m.id == id), hasLength(1));
        expectNoPlaintext(h.server, 'tajne');
      },
    );

    test('edycja: zaszyfrowana z plikami oryginału, bez cytatów', () async {
      final m = h.server.postEncrypted(
        'r1',
        fakeEncrypt('k1', {
          'msg': 'z plikiem',
          'attachments': [
            {'title': 'plik.txt', 'title_link': '/file-upload/f1/plik.txt'},
          ],
        }),
        author: meRef,
      );
      await settle();
      await h.messages.edit(m.id, 'tajna poprawka');
      await settle();
      final edited = (await h.local(m.id))!;
      expect(edited.text, 'tajna poprawka');
      expect(edited.attachments.single.title, 'plik.txt');
      expectNoPlaintext(h.server, 'tajna');
      expect(h.server.count('updateMessage'), 0);
    });

    test(
      'edycja bez klucza albo po wyłączeniu szyfrowania jest blokowana',
      () async {
        final id = await h.messages.send('r1', 'moja');
        await settle();
        cipher.keys.clear();
        await expectLater(
          h.messages.edit(id, 'tajne bez klucza'),
          throwsA(
            isA<RcE2eBlockedException>().having(
              (e) => e.reason,
              'reason',
              E2eSendBlockReason.waitingForKey,
            ),
          ),
        );
        cipher.keys['r1'] = 'k1';
        h.server.changeRoom('r1', (r) => r.copyWith(encrypted: false));
        await settle();
        await expectLater(
          h.messages.edit(id, 'tajne po wyłączeniu'),
          throwsA(isA<RcE2eBlockedException>()),
        );
        expectNoPlaintext(h.server, 'tajne');
        await h.account.allowPlaintext('r1');
        await h.messages.edit(id, 'jawna po zgodzie');
        expect(h.server.messages[id]!.text, 'jawna po zgodzie');
      },
    );

    test('dyskusja z pierwszą wiadomością w pokoju szyfrowanym: treść nie wychodzi', () async {
      await expectLater(
        h.operations.createDiscussion(
          parentRid: 'r1',
          name: 'nazwa jest jawna',
          reply: 'tajne w dyskusji',
        ),
        throwsA(
          isA<RcApiException>().having(
            (e) => e.code,
            'code',
            'error-invalid-arguments',
          ),
        ),
      );
      expect(h.server.count('createDiscussion'), 0);
      // Bez pierwszej wiadomości dyskusja powstaje jak w kliencie web.
      await h.operations.createDiscussion(parentRid: 'r1', name: 'bez treści');
      expect(h.server.count('createDiscussion'), 1);
    });

    test('wylogowanie usuwa klucze E2EE', () async {
      await h.account.wipe();
      expect(cipher.forgotten, 1);
    });
  });

  test(
    'restart: kolejka nie idzie jawnie przed startem E2EE, potem zaszyfrowana',
    () async {
      final dir = await Directory.systemTemp.createTemp('rc_data_e2e');
      addTearDown(() => dir.delete(recursive: true));
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      addTearDown(
        () => driftRuntimeOptions.dontWarnAboutMultipleDatabases = false,
      );
      final file = File('${dir.path}/konto.sqlite');
      final first = harness(executor: NativeDatabase(file));
      first.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
      cipher.keys['r1'] = 'k1';
      await first.connect();
      first.server.fail('sendEncrypted', const RcNetworkException('offline'));
      first.realtime.disconnect();
      final id = await first.messages.send('r1', 'tajne przed restartem');
      await first.idle();
      expect((await first.local(id))!.delivery, DeliveryStatus.waiting);
      await first.account.stop();
      await first.dispose();

      h = harness(executor: NativeDatabase(file), ready: false);
      h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
      await h.connect();
      await settle();
      final blocked = (await h.local(id))!;
      expect(blocked.delivery, DeliveryStatus.waiting);
      expect(blocked.sendBlock, E2eSendBlockReason.notReady);
      expectNoPlaintext(h.server, 'tajne');
      cipher.keys['r1'] = 'k1';
      cipher.becomeReady();
      await settle();
      expect((await h.local(id))!.delivery, DeliveryStatus.sent);
      expect(h.server.messages[id]!.systemType, 'e2e');
      expectNoPlaintext(h.server, 'tajne');
    },
  );

  test('bez klienta E2EE: szyfrowane nieodszyfrowane, w pokoju szyfrowanym nic jawnie', () async {
    h = Harness();
    addTearDown(h.dispose);
    h.server.addRoom('r1', type: RoomType.privateGroup, encrypted: true);
    final m = h.server.postEncrypted('r1', fakeEncrypt('k1', {'msg': 'tajne'}));
    await h.connect();
    await h.messages.openRoom('r1');
    await h.idle();
    final stored = (await h.local(m.id))!;
    expect(stored.text, isEmpty);
    expect(stored.e2e, E2eMessageState.notReady);
    final id = await h.messages.send('r1', 'tajne moje');
    await h.idle();
    expect((await h.local(id))!.sendBlock, E2eSendBlockReason.notReady);
    expectNoPlaintext(h.server, 'tajne');
  });
}
