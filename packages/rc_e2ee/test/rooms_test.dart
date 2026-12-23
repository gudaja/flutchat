// E2E-02 i E2E-05: klucze pokoi, wyścig, kolejka oczekujących, sugestie, rotacja, włączanie
// szyfrowania, wejście i wyjście członka.

import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:test/test.dart';

import 'support/clients.dart';
import 'support/fake_server.dart';

void main() {
  late FakeE2eServer server;

  setUp(() => server = FakeE2eServer());

  Future<Json> send(E2eClient client, String rid, String text) async {
    final sent = await client.sendText(id: newRcId(), rid: rid, text: text);
    return sent!;
  }

  test(
    'pierwszy członek tworzy klucz, drugi dostaje go przez sugestię',
    () async {
      final (alice, _) = await readyClient(server, 'alice');
      final (bob, _) = await readyClient(server, 'bob');
      server.createRoom('r1', ['alice', 'bob']);
      final clients = {'alice': alice, 'bob': bob};

      await syncClient(alice, server, 'alice');
      expect(alice.roomState('r1'), E2eRoomState.ready);
      final keyId = server.rooms['r1']!.e2eKeyId!;
      expect(keyId, hasLength(36));
      expect(server.sub('r1', 'alice')!.e2eKey, startsWith(keyId));
      expect(server.sub('r1', 'alice')!.e2eKey, hasLength(36 + 344));
      // Alicja od razu zaproponowała klucz Bobowi (`encryptKeyForOtherParticipants`).
      expect(server.sub('r1', 'bob')!.suggestedKey, isNotNull);

      await syncAll(server, clients);
      expect(bob.roomState('r1'), E2eRoomState.ready);
      expect(bob.roomKeyId('r1'), keyId);
      expect(server.sub('r1', 'bob')!.e2eKey, isNotNull);

      final message = await send(alice, 'r1', 'cześć Bob');
      expect(await decryptedText(bob, message), 'cześć Bob');
      final reply = await send(bob, 'r1', 'cześć Alicjo');
      expect(await decryptedText(alice, reply), 'cześć Alicjo');
    },
  );

  test('wyścig: dwie osoby tworzą klucz naraz, wygrywa jedna, druga czeka', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final (bob, _) = await readyClient(server, 'bob');
    server.createRoom('r1', ['alice', 'bob']);
    final room = E2eRoomInfo.fromRoomJson(server.rooms['r1']!.toJson())!;
    // Oboje widzą pokój bez klucza i zaczynają uzgadnianie w tej samej chwili.
    alice.updateRoom(room);
    bob.updateRoom(room);
    await Future.wait([alice.idle(), bob.idle()]);

    final states = {alice.roomState('r1'), bob.roomState('r1')};
    expect(states, {E2eRoomState.ready, E2eRoomState.waitingKeys});
    final winner = alice.roomState('r1') == E2eRoomState.ready ? alice : bob;
    final loser = identical(winner, alice) ? bob : alice;
    expect(winner.roomKeyId('r1'), server.rooms['r1']!.e2eKeyId);

    await syncAll(server, {'alice': alice, 'bob': bob});
    expect(loser.roomState('r1'), E2eRoomState.ready);
    expect(loser.roomKeyId('r1'), winner.roomKeyId('r1'));
    final message = await send(loser, 'r1', 'po wyścigu');
    expect(await decryptedText(winner, message), 'po wyścigu');
  });

  test('kolejka: członek z kluczami założonymi później dostaje klucz przy rozdawaniu', () async {
    final (alice, _) = await readyClient(server, 'alice');
    server.createRoom('r1', ['alice', 'carol']);
    await syncClient(alice, server, 'alice');
    expect(alice.roomState('r1'), E2eRoomState.ready);
    final before = await send(alice, 'r1', 'zanim Carol miała klucze');

    // Carol zakłada klucze: serwer wpisuje ją do kolejki pokoju.
    final (carol, _) = await readyClient(server, 'carol');
    expect(server.rooms['r1']!.waiting.keys, contains('carol'));
    await syncClient(alice, server, 'alice');
    await alice.distributeKeys();
    expect(server.sub('r1', 'carol')!.suggestedKey, isNotNull);
    expect(server.rooms['r1']!.waiting, isEmpty);

    await syncClient(carol, server, 'carol');
    expect(carol.roomState('r1'), E2eRoomState.ready);
    expect(await decryptedText(carol, before), 'zanim Carol miała klucze');
  });

  test(
    'prośba o klucz z DDP: oczekujący prosi, członek z kluczem odpowiada',
    () async {
      final requests = <(String, String)>[];
      final (alice, _) = await readyClient(server, 'alice');
      server.createRoom('r1', ['alice']);
      await syncClient(alice, server, 'alice');
      server.addMember('r1', 'bob');
      final bob = fakeClient(
        server,
        'bob',
        requestRoomKey: (rid, keyId) async => requests.add((rid, keyId)),
      );
      await bob.start();
      await bob.confirmPasswordSaved();
      server.rooms['r1']!.waiting.clear(); // bez kolejki: tylko prośba DDP
      await syncClient(bob, server, 'bob');
      expect(bob.roomState('r1'), E2eRoomState.waitingKeys);
      expect(requests, [('r1', server.rooms['r1']!.e2eKeyId!)]);

      await alice.onKeyRequest('r1', 'inny-klucz');
      expect(server.sub('r1', 'bob')!.suggestedKey, isNull);
      await alice.onKeyRequest(requests.single.$1, requests.single.$2);
      expect(server.sub('r1', 'bob')!.suggestedKey, isNotNull);
      await syncClient(bob, server, 'bob');
      expect(bob.roomState('r1'), E2eRoomState.ready);
    },
  );

  test('zły zaproponowany klucz: odrzucenie, bez pętli (limit w sesji)', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final bobApi = server.api('bob');
    final (bob, _) = await readyClient(server, 'bob', api: bobApi);
    server.createRoom('r1', ['alice', 'bob']);
    await syncClient(alice, server, 'alice');
    final keyId = server.rooms['r1']!.e2eKeyId!;

    // Ktoś (np. stary klient) podsuwa Bobowi klucz zaszyfrowany cudzym kluczem RSA.
    final stranger = await UserKeyPair.generate();
    Future<String> garbage() async {
      final key = await RoomKey.generate();
      return wrapForUser(keyId, key.jwkString, stranger.publicKey);
    }

    for (var i = 0; i < 5; i++) {
      server.sub('r1', 'bob')!.suggestedKey = await garbage();
      server.rooms['r1']!.waiting.remove('bob');
      await syncClient(bob, server, 'bob');
    }
    expect(
      bobApi.count('e2e.rejectSuggestedGroupKey'),
      E2eClient.maxRejectionsPerRoom,
    );
    expect(bobApi.count('e2e.acceptSuggestedGroupKey'), 0);
    expect(bob.roomState('r1'), isNot(E2eRoomState.ready));

    // Ta sama sugestia w kolejnych zdarzeniach nie jest przetwarzana ponownie.
    await syncClient(bob, server, 'bob');
    await syncClient(bob, server, 'bob');
    expect(
      bobApi.count('e2e.rejectSuggestedGroupKey') +
          bobApi.count('e2e.acceptSuggestedGroupKey'),
      E2eClient.maxRejectionsPerRoom,
    );

    // Dobry klucz nadal przechodzi.
    server.sub('r1', 'bob')!.suggestedKey = null;
    await alice.onKeyRequest('r1', keyId);
    await syncClient(bob, server, 'bob');
    expect(bob.roomState('r1'), E2eRoomState.ready);
  });

  test(
    'nieaktualny zaproponowany klucz (inne id niż pokoju) jest odrzucany',
    () async {
      final (alice, _) = await readyClient(server, 'alice');
      final bobApi = server.api('bob');
      final (bob, _) = await readyClient(server, 'bob', api: bobApi);
      server.createRoom('r1', ['alice', 'bob']);
      await syncClient(alice, server, 'alice');
      final bobPublic = server.keys['bob']!.publicKey!;
      final old = await RoomKey.generate();
      server.sub('r1', 'bob')!.suggestedKey = await wrapForUser(
        'stary-klucz',
        old.jwkString,
        bobPublic,
      );
      await syncClient(bob, server, 'bob');
      expect(bobApi.count('e2e.rejectSuggestedGroupKey'), 1);
      expect(bobApi.count('e2e.acceptSuggestedGroupKey'), 0);
    },
  );

  test('sugestia innego klucza pod id, które już mam: odrzucona, mój E2EKey bez zmian', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final bobApi = server.api('bob');
    final (bob, bobPassword) = await readyClient(server, 'bob', api: bobApi);
    server.createRoom('r1', ['alice', 'bob']);
    await syncAll(server, {'alice': alice, 'bob': bob});
    final keyId = server.rooms['r1']!.e2eKeyId!;
    final bobKey = server.sub('r1', 'bob')!.e2eKey;
    final accepted = bobApi.count('e2e.acceptSuggestedGroupKey');

    // Ktoś podsuwa Bobowi inny klucz pod tym samym id. Przyjęcie (accept) kazałoby
    // serwerowi zapisać go jako E2EKey Boba: nowe urządzenie Boba szyfrowałoby nim.
    final forged = await RoomKey.generate();
    server.sub('r1', 'bob')!.suggestedKey = await wrapForUser(
      keyId,
      forged.jwkString,
      server.keys['bob']!.publicKey!,
    );
    await syncClient(bob, server, 'bob');
    expect(bobApi.count('e2e.acceptSuggestedGroupKey'), accepted);
    expect(server.sub('r1', 'bob')!.e2eKey, bobKey);
    final m = await send(alice, 'r1', 'dalej działa');
    expect(await decryptedText(bob, m), 'dalej działa');

    final device = fakeClient(server, 'bob');
    await device.start();
    await device.enterPassword(bobPassword);
    await syncClient(device, server, 'bob');
    expect(await decryptedText(device, m), 'dalej działa');
  });

  test(
    'oldRoomKeys z id bieżącego klucza nie przesłania bieżącego klucza',
    () async {
      final (alice, _) = await readyClient(server, 'alice');
      final (bob, _) = await readyClient(server, 'bob');
      server.createRoom('r1', ['alice', 'bob']);
      await syncAll(server, {'alice': alice, 'bob': bob});
      final keyId = server.rooms['r1']!.e2eKeyId!;
      final m = await send(alice, 'r1', 'prawdziwa');

      // Ktoś (członek przez suggestedOldRoomKeys albo serwer) dopisuje „stary” klucz pod id
      // bieżącego klucza.
      final forged = await RoomKey.generate();
      server.sub('r1', 'bob')!.oldRoomKeys = [
        E2eOldRoomKey(
          e2eKeyId: keyId,
          e2eKey: await wrapForUser(
            keyId,
            forged.jwkString,
            server.keys['bob']!.publicKey!,
          ),
        ).toJson(),
      ];
      await syncClient(bob, server, 'bob');
      expect(await decryptedText(bob, m), 'prawdziwa');
      final later = await send(alice, 'r1', 'dalej');
      expect(await decryptedText(bob, later), 'dalej');
    },
  );

  test('bez gotowych kluczy użytkownika sugestia nie jest odrzucana', () async {
    final (alice, password) = await readyClient(server, 'bob');
    server.createRoom('r1', ['bob', 'alice']);
    await syncClient(alice, server, 'bob');
    final api = server.api('bob');
    final device = fakeClient(server, 'bob', api: api);
    await device.start();
    expect(device.state, E2eState.enterPassword);
    server.sub('r1', 'bob')!.suggestedKey = server.sub('r1', 'bob')!.e2eKey;
    await syncClient(device, server, 'bob');
    expect(api.count('e2e.rejectSuggestedGroupKey'), 0);
    await device.enterPassword(password);
    await syncClient(device, server, 'bob');
    expect(device.roomState('r1'), E2eRoomState.ready);
  });

  test('rotacja: nowy klucz, stara historia z oldRoomKeys', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final (bob, bobPassword) = await readyClient(server, 'bob');
    server.createRoom('r1', ['alice', 'bob']);
    final clients = {'alice': alice, 'bob': bob};
    await syncAll(server, clients);
    final oldKey = server.rooms['r1']!.e2eKeyId!;
    final before = await send(bob, 'r1', 'przed rotacją');

    await alice.resetRoomKey('r1');
    final newKey = server.rooms['r1']!.e2eKeyId!;
    expect(newKey, isNot(oldKey));
    expect(alice.roomKeyId('r1'), newKey);
    expect(server.rooms['r1']!.waiting.keys, ['bob']);
    expect(server.sub('r1', 'bob')!.e2eKey, isNull);
    final after = await send(alice, 'r1', 'po rotacji');
    expect((after['content']! as Json)['kid'], newKey);
    // Alicja czyta starą historię od razu (stary klucz w pamięci).
    expect(await decryptedText(alice, before), 'przed rotacją');

    await syncAll(server, clients);
    expect(bob.roomKeyId('r1'), newKey);
    expect(await decryptedText(bob, after), 'po rotacji');
    expect(await decryptedText(bob, before), 'przed rotacją');

    // Nowe urządzenie Boba: stara wiadomość z oldRoomKeys z serwera.
    final device = fakeClient(server, 'bob');
    await device.start();
    await device.enterPassword(bobPassword);
    await syncClient(device, server, 'bob');
    expect(server.sub('r1', 'bob')!.oldRoomKeys, isNotEmpty);
    expect(await decryptedText(device, before), 'przed rotacją');
    expect(await decryptedText(device, after), 'po rotacji');
  });

  test('rotacja: pokój z nowym kluczem przed subskrypcją nie przyjmuje starego E2EKey jako nowego', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final (bob, _) = await readyClient(server, 'bob');
    final (carol, _) = await readyClient(server, 'carol');
    server.createRoom('r1', ['alice', 'bob', 'carol']);
    final clients = {'alice': alice, 'bob': bob, 'carol': carol};
    await syncAll(server, clients);
    final oldKey = server.rooms['r1']!.e2eKeyId!;
    expect(bob.roomKeyId('r1'), oldKey);

    // Carol wychodzi, Alicja rotuje klucz, żeby Carol nie czytała nowych wiadomości.
    server.removeMember('r1', 'carol');
    await alice.resetRoomKey('r1');
    final newKey = server.rooms['r1']!.e2eKeyId!;

    // Bob dostaje najpierw zdarzenie pokoju (nowe e2eKeyId), a zmiana subskrypcji
    // (usunięty E2EKey) jeszcze nie doszła: w pamięci ma stary E2EKey.
    bob.updateRoom(E2eRoomInfo.fromRoomJson(server.rooms['r1']!.toJson())!);
    await bob.idle();
    expect(bob.roomKeyId('r1'), newKey);
    expect(bob.roomState('r1'), isNot(E2eRoomState.ready));
    expect(
      await bob.prepareText('r1', 'nie starym kluczem'),
      isA<E2eSendBlocked>(),
    );

    // Po dojściu subskrypcji i rozdaniu klucza Bob szyfruje nowym kluczem.
    await syncAll(server, {'alice': alice, 'bob': bob});
    expect(bob.roomState('r1'), E2eRoomState.ready);
    final late = await send(bob, 'r1', 'po rotacji');
    expect(await decryptedText(alice, late), 'po rotacji');
    expect(await carol.decryptMessage(late), isA<E2eUndecryptable>());
  });

  test('reset klucza bez klucza pokoju (czekam na klucz), jak w web', () async {
    final (alice, _) = await readyClient(server, 'alice');
    server.createRoom('r1', ['alice']);
    await syncClient(alice, server, 'alice');
    final oldKey = server.rooms['r1']!.e2eKeyId!;
    server.addMember('r1', 'bob');
    final (bob, _) = await readyClient(server, 'bob');
    server.rooms['r1']!.waiting.clear(); // nikt nie odda klucza
    await syncClient(bob, server, 'bob');
    expect(bob.roomState('r1'), E2eRoomState.waitingKeys);

    await bob.resetRoomKey('r1');
    final newKey = server.rooms['r1']!.e2eKeyId!;
    expect(newKey, isNot(oldKey));
    expect(bob.roomState('r1'), E2eRoomState.ready);
    final sent = await send(bob, 'r1', 'po resecie');
    expect((sent['content']! as Json)['kid'], newKey);

    // Alicja (miała klucz) czeka w kolejce i dostaje nowy od Boba.
    expect(server.rooms['r1']!.waiting.keys, ['alice']);
    await syncAll(server, {'alice': alice, 'bob': bob});
    expect(alice.roomKeyId('r1'), newKey);
    expect(await decryptedText(alice, sent), 'po resecie');
  });

  test('rotacja bez uprawnienia: błąd, klucz bez zmian', () async {
    final (alice, _) = await readyClient(server, 'alice');
    server.createRoom('r1', ['alice']);
    await syncClient(alice, server, 'alice');
    final keyId = alice.roomKeyId('r1');
    server.notAllowedToReset.add('alice');
    await expectLater(
      alice.resetRoomKey('r1'),
      throwsA(isA<RcForbiddenException>()),
    );
    expect(alice.roomKeyId('r1'), keyId);
    expect(alice.roomState('r1'), E2eRoomState.ready);
  });

  test('włączanie i wyłączanie szyfrowania pokoju', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final (bob, _) = await readyClient(server, 'bob');
    server.createRoom('r1', ['alice', 'bob'], encrypted: false);
    final clients = {'alice': alice, 'bob': bob};
    await syncAll(server, clients);
    expect(await alice.prepareText('r1', 'jawna'), isA<E2eSendPlain>());
    expect(alice.roomState('r1'), isNull);
    expect(server.rooms['r1']!.e2eKeyId, isNull);

    await alice.setRoomEncrypted('r1', encrypted: true);
    await alice.idle();
    expect(server.rooms['r1']!.encrypted, isTrue);
    expect(alice.roomState('r1'), E2eRoomState.ready);
    await syncAll(server, clients);
    final secret = await send(bob, 'r1', 'tajna');
    expect(await decryptedText(alice, secret), 'tajna');

    await alice.setRoomEncrypted('r1', encrypted: false);
    await syncAll(server, clients);
    expect(await alice.prepareText('r1', 'znowu jawna'), isA<E2eSendPlain>());
    // Bob nie wyłączał szyfrowania sam: dopóki nie potwierdzi, nie wysyła jawnie.
    expect(
      await bob.prepareText('r1', 'znowu jawna'),
      isA<E2eSendBlocked>().having(
        (b) => b.reason,
        'reason',
        E2eBlockReason.encryptionDisabled,
      ),
    );
    bob.allowPlaintext('r1');
    expect(await bob.prepareText('r1', 'znowu jawna'), isA<E2eSendPlain>());
    // Historia z czasu szyfrowania nadal się odszyfrowuje.
    expect(await decryptedText(alice, secret), 'tajna');

    await bob.setRoomEncrypted('r1', encrypted: true);
    await syncAll(server, clients);
    expect(await alice.prepareText('r1', 'x'), isA<E2eSendEncrypted>());
  });

  test('serwer nagle zgłasza encrypted: false: bez potwierdzenia nic nie idzie jawnie', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final bobApi = server.api('bob');
    final (bob, _) = await readyClient(server, 'bob', api: bobApi);
    server.createRoom('r1', ['alice', 'bob']);
    await syncAll(server, {'alice': alice, 'bob': bob});
    final sent = await send(bob, 'r1', 'pierwsza');

    // Złośliwy albo pomylony serwer: pokój „nieszyfrowany” bez niczyjej zmiany ustawień.
    server.rooms['r1']!.encrypted = false;
    await syncClient(bob, server, 'bob');
    final decision = await bob.prepareText('r1', 'tajne dalej');
    expect(
      decision,
      isA<E2eSendBlocked>().having(
        (b) => b.reason,
        'reason',
        E2eBlockReason.encryptionDisabled,
      ),
    );
    await expectLater(
      bob.sendText(id: newRcId(), rid: 'r1', text: 'tajne dalej'),
      throwsA(isA<E2eBlockedException>()),
    );
    await expectLater(
      bob.editText(rid: 'r1', id: sent['_id']! as String, text: 'tajne'),
      throwsA(isA<E2eBlockedException>()),
    );
    expect(server.traffic.where((r) => r.body.contains('tajne')), isEmpty);

    // Ponowne włączenie zdejmuje blokadę.
    server.rooms['r1']!.encrypted = true;
    await syncClient(bob, server, 'bob');
    expect(await bob.prepareText('r1', 'x'), isA<E2eSendEncrypted>());
  });

  test(
    'pokój szyfrowany o nieznanym typie albo bez secure context: blokada',
    () async {
      final (alice, _) = await readyClient(server, 'alice');
      alice.updateRoom(
        E2eRoomInfo.fromRoomJson({'_id': 'x1', 'encrypted': true})!,
      );
      expect(await alice.prepareText('x1', 'tajne'), isA<E2eSendBlocked>());

      server.createRoom('r1', ['alice']);
      await syncClient(alice, server, 'alice');
      final insecure = E2eClient(
        api: server.api('alice'),
        store: MemoryE2eKeyStore(),
        secureContext: false,
        distributionInterval: Duration.zero,
      );
      await insecure.start();
      expect(insecure.state, E2eState.disabled);
      insecure.updateRoom(
        E2eRoomInfo.fromRoomJson(server.rooms['r1']!.toJson())!,
      );
      expect(await insecure.prepareText('r1', 'tajne'), isA<E2eSendBlocked>());
      await expectLater(
        insecure.sendText(id: 'm', rid: 'r1', text: 'tajne'),
        throwsA(isA<E2eBlockedException>()),
      );
    },
  );

  test('pokój publiczny nie jest szyfrowany', () async {
    final (alice, _) = await readyClient(server, 'alice');
    server.createRoom('c1', ['alice'], type: RoomType.channel);
    await syncClient(alice, server, 'alice');
    expect(await alice.prepareText('c1', 'x'), isA<E2eSendPlain>());
    expect(server.rooms['c1']!.e2eKeyId, isNull);
  });

  test(
    'wejście i wyjście członka; po wyjściu i rotacji nie czyta nowych',
    () async {
      final (alice, _) = await readyClient(server, 'alice');
      final (bob, _) = await readyClient(server, 'bob');
      final (carol, _) = await readyClient(server, 'carol');
      server.createRoom('r1', ['alice', 'bob']);
      final clients = {'alice': alice, 'bob': bob, 'carol': carol};
      await syncAll(server, clients);
      final early = await send(alice, 'r1', 'przed Carol');

      server.addMember('r1', 'carol');
      expect(server.rooms['r1']!.waiting.keys, ['carol']);
      await syncAll(server, clients);
      expect(carol.roomState('r1'), E2eRoomState.ready);
      expect(await decryptedText(carol, early), 'przed Carol');

      server.removeMember('r1', 'carol');
      carol.removeRoom('r1');
      expect(carol.roomState('r1'), isNull);
      await alice.resetRoomKey('r1');
      await syncAll(server, clients);
      final late = await send(bob, 'r1', 'po wyjściu Carol');
      expect(await decryptedText(alice, late), 'po wyjściu Carol');
      final forCarol = await carol.decryptMessage(late);
      expect(forCarol, isA<E2eUndecryptable>());
      expect(server.sub('r1', 'carol'), isNull);
    },
  );

  test('rozmowa bezpośrednia jest szyfrowana jak grupa prywatna', () async {
    final (alice, _) = await readyClient(server, 'alice');
    final (bob, _) = await readyClient(server, 'bob');
    server.createRoom('d1', ['alice', 'bob'], type: RoomType.direct);
    await syncAll(server, {'alice': alice, 'bob': bob});
    final m = await send(alice, 'd1', 'prywatnie');
    expect(await decryptedText(bob, m), 'prywatnie');
    expect(
      jsonEncode(server.rooms['d1']!.messages),
      isNot(contains('prywatnie')),
    );
  });
}
