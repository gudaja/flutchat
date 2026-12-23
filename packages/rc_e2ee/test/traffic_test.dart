// Przechwycony ruch całego przepływu E2EE: żadna treść jawna, hasło ani klucz nie wychodzi z
// klienta. (Ten sam test na żywym serwerze, z przechwyceniem HTTP: live_e2e_test.dart.)

import 'dart:convert';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:test/test.dart';

import 'support/clients.dart';
import 'support/fake_server.dart';

void main() {
  test('pełny przepływ bez jawnych danych w żądaniach', () async {
    final server = FakeE2eServer();
    final aliceStore = MemoryE2eKeyStore();
    final bobStore = MemoryE2eKeyStore();
    final (alice, alicePassword) = await readyClient(
      server,
      'alice',
      store: aliceStore,
    );
    final (bob, bobPassword) = await readyClient(
      server,
      'bob',
      store: bobStore,
    );
    final (carol, _) = await readyClient(server, 'carol');
    server.createRoom('r1', ['alice', 'bob']);
    final clients = {'alice': alice, 'bob': bob, 'carol': carol};
    await syncAll(server, clients);

    const texts = [
      'JAWNY-TEKST-1 zażółć',
      'JAWNY-TEKST-2 odpowiedź w wątku',
      'JAWNY-TEKST-3 po edycji',
      'JAWNY-TEKST-4 po rotacji',
      'JAWNY-OPIS-PLIKU',
    ];
    final first = (await alice.sendText(
      id: newRcId(),
      rid: 'r1',
      text: texts[0],
    ))!;
    await bob.sendText(
      id: newRcId(),
      rid: 'r1',
      text: texts[1],
      threadId: first['_id']! as String,
    );
    await alice.editText(
      rid: 'r1',
      id: first['_id']! as String,
      text: texts[2],
    );
    await bob.sendText(
      id: newRcId(),
      rid: 'r1',
      text: '[ ](http://chat.example/group/r1?msg=${first['_id']}) cytuję',
    );
    final fileBytes = utf8.encode('JAWNA-TRESC-PLIKU ' * 50);
    await E2eFiles(alice, server.api('alice')).send(
      'r1',
      name: 'JAWNA-NAZWA-PLIKU.txt',
      mimeType: 'text/plain',
      length: fileBytes.length,
      read: () => Stream.value(fileBytes),
      text: texts[4],
    );
    server.addMember('r1', 'carol');
    await syncAll(server, clients);
    await alice.resetRoomKey('r1');
    await syncAll(server, clients);
    await carol.sendText(id: newRcId(), rid: 'r1', text: texts[3]);
    await alice.changePassword('JAWNE-NOWE-HASLO');

    // Sekrety: hasła, części klucza prywatnego, klucze pokoju (bieżący i stary).
    final secrets = <String>[
      ...texts,
      'JAWNA-TRESC-PLIKU',
      'JAWNA-NAZWA-PLIKU',
      'JAWNE-NOWE-HASLO',
      alicePassword,
      bobPassword,
    ];
    for (final store in [aliceStore, bobStore]) {
      final local = (await store.read())!;
      final jwk = jsonDecode(local.privateKey) as Json;
      secrets.addAll([
        for (final f in ['d', 'p', 'q', 'dp', 'dq', 'qi']) jwk[f]! as String,
      ]);
    }
    final aliceKeys = await UserKeyPair.load(
      publicKey: (await aliceStore.read())!.publicKey,
      privateKey: (await aliceStore.read())!.privateKey,
    );
    final sub = server.sub('r1', 'alice')!;
    for (final wrapped in [
      sub.e2eKey!,
      for (final old in sub.oldRoomKeys) old['E2EKey']! as String,
    ]) {
      final jwk =
          jsonDecode((await aliceKeys.unwrap(wrapped)).jwkString) as Json;
      secrets.add(jwk['k']! as String);
    }

    expect(server.traffic.length, greaterThan(30));
    expect(
      server.traffic.map((r) => r.endpoint),
      containsAll([
        'chat.sendMessage',
        'chat.update',
        'rooms.media',
        'rooms.media[file]',
        'rooms.mediaConfirm',
        'e2e.resetRoomKey',
        'e2e.provideUsersSuggestedGroupKeys',
        'e2e.setUserPublicAndPrivateKeys',
      ]),
    );
    for (final request in server.traffic) {
      for (final secret in secrets) {
        expect(
          request.body.contains(secret),
          isFalse,
          reason: '${request.endpoint} zawiera sekret',
        );
      }
      if (request.endpoint == 'chat.sendMessage') {
        final message = (jsonDecode(request.body) as Json)['message']! as Json;
        expect(message['msg'], '');
        expect(message['t'], 'e2e');
      }
      if (request.endpoint == 'rooms.mediaConfirm') {
        expect((jsonDecode(request.body) as Json)['msg'], '');
      }
    }
  });
}
