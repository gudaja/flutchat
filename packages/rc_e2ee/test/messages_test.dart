// E2E-03: wiadomości szyfrowane.

import 'dart:convert';
import 'dart:math';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/messages.dart';
import 'package:test/test.dart';

import 'support/clients.dart';
import 'support/fake_server.dart';
import 'support/vectors.dart';

void main() {
  late FakeE2eServer server;
  late E2eClient alice;
  late E2eClient bob;
  late String alicePassword;

  setUp(() async {
    server = FakeE2eServer();
    (alice, alicePassword) = await readyClient(server, 'alice');
    (bob, _) = await readyClient(server, 'bob');
    server.createRoom('r1', ['alice', 'bob']);
    await syncAll(server, {'alice': alice, 'bob': bob});
    expect(bob.roomState('r1'), E2eRoomState.ready);
  });

  Future<Json> send(
    E2eClient client,
    String text, {
    String? threadId,
    bool showInChannel = false,
  }) async => (await client.sendText(
    id: newRcId(),
    rid: 'r1',
    text: text,
    threadId: threadId,
    showInChannel: showInChannel,
  ))!;

  test(
    'wysłanie: msg puste, t e2e, content v2; odbiorca odszyfrowuje',
    () async {
      final sent = await send(alice, 'Tajna wiadomość 🔐');
      final request = server.traffic.lastWhere(
        (r) => r.endpoint == 'chat.sendMessage',
      );
      final body = (jsonDecode(request.body) as Json)['message']! as Json;
      expect(body['msg'], '');
      expect(body['t'], 'e2e');
      expect(body['e2e'], 'pending');
      final content = body['content']! as Json;
      expect(content['algorithm'], 'rc.v2.aes-sha2');
      expect(content['kid'], server.rooms['r1']!.e2eKeyId);
      expect(base64.decode(content['iv']! as String), hasLength(12));
      expect(request.body, isNot(contains('Tajna')));

      final result = await bob.decryptMessage(sent);
      expect(result, isA<E2eDecrypted>());
      final message = result.message;
      expect(message['msg'], 'Tajna wiadomość 🔐');
      expect(message['e2e'], 'done');
      expect(message.containsKey('content'), isFalse);
      expect(
        Message.fromJson({...message, 'ts': message['ts']}).text,
        'Tajna wiadomość 🔐',
      );
    },
  );

  test(
    'tekst zaczynający się od / w pokoju szyfrowanym nie idzie jawnie',
    () async {
      // Komendy idą przez `commands.run` (CommandsCubit), nie przez wysyłkę wiadomości. Tekst,
      // który trafia tutaj, to wiadomość: np. nieznana komenda przy
      // `Message_AllowUnrecognizedSlashCommand` albo ścieżka pliku.
      expect(
        await alice.prepareText('r1', '/home/ala/tajne.txt'),
        isA<E2eSendEncrypted>(),
      );
      final sent = await alice.sendText(
        id: newRcId(),
        rid: 'r1',
        text: '/nieznana tajne dane',
      );
      expect(sent, isNotNull);
      expect(await decryptedText(bob, sent!), '/nieznana tajne dane');
      final edited = await alice.editText(
        rid: 'r1',
        id: sent['_id']! as String,
        text: '/inna tajna treść',
      );
      expect(edited, isTrue);
      expect(server.traffic.where((r) => r.body.contains('tajn')), isEmpty);
    },
  );

  test('pokój nieznany albo bez klucza: blokada, nigdy jawnie', () async {
    expect(
      await alice.prepareText('nieznany', 'x'),
      isA<E2eSendBlocked>().having(
        (b) => b.reason,
        'reason',
        E2eBlockReason.unknownRoom,
      ),
    );
    server.createRoom('r2', ['alice', 'bob']);
    await syncClient(alice, server, 'alice');
    // Pokój r2 dostał klucz Alicji, Bob jeszcze go nie przyjął.
    bob.updateRoom(E2eRoomInfo.fromRoomJson(server.rooms['r2']!.toJson())!);
    await bob.idle();
    expect(
      await bob.prepareText('r2', 'x'),
      isA<E2eSendBlocked>().having(
        (b) => b.reason,
        'reason',
        E2eBlockReason.waitingForKey,
      ),
    );
    await expectLater(
      bob.sendText(id: 'x', rid: 'r2', text: 'tajne'),
      throwsA(isA<E2eBlockedException>()),
    );
    expect(server.traffic.where((r) => r.body.contains('tajne')), isEmpty);
  });

  test('wzmianki jawne w e2eMentions', () async {
    await send(
      alice,
      'hej @bob i @all, zobacz #general oraz [link](http://x/@carol)',
    );
    final body = jsonDecode(
      server.traffic.lastWhere((r) => r.endpoint == 'chat.sendMessage').body,
    ) as Json;
    expect((body['message']! as Json)['e2eMentions'], {
      'e2eUserMentions': ['@bob', '@all'],
      'e2eChannelMentions': ['#general'],
    });
    expect(parseMentions('@a@server.com:x i >@b').userMentions, [
      '@a@server.com:x',
      '>@b',
    ]);
  });

  test('wzmianki wyłączone ustawieniem serwera', () async {
    final client = E2eClient(
      api: server.api('alice'),
      store: MemoryE2eKeyStore(),
      settings: const E2eSettings(enabled: true, mentions: false),
      secureContext: true,
      distributionInterval: Duration.zero,
    );
    await client.start();
    await client.enterPassword(alicePassword);
    await syncClient(client, server, 'alice');
    final out = await client.prepareText('r1', '@bob');
    expect((out as E2eSendEncrypted).mentions, isNull);
  });

  test('wątki: tmid i tshow jawne, treść szyfrowana', () async {
    final root = await send(alice, 'początek wątku');
    final reply = await send(
      bob,
      'odpowiedź',
      threadId: root['_id']! as String,
      showInChannel: true,
    );
    expect(reply['tmid'], root['_id']);
    expect(reply['tshow'], isTrue);
    final decrypted = (await alice.decryptMessage(reply)).message;
    expect(decrypted['msg'], 'odpowiedź');
    expect(decrypted['tmid'], root['_id']);
  });

  test('edycja zastępuje treść, zachowuje załączniki pliku', () async {
    final sent = await send(alice, 'przed edycją');
    final id = sent['_id']! as String;
    expect(await alice.editText(rid: 'r1', id: id, text: 'po edycji'), isTrue);
    final edited = (await server.api('bob').rawMessage(id))!;
    expect(await decryptedText(bob, edited), 'po edycji');
    final update = server.traffic.lastWhere((r) => r.endpoint == 'chat.update');
    expect(update.body, isNot(contains('po edycji')));

    final withFile = {
      'msg': 'opis',
      'attachments': [
        {'title': 'plik.txt', 'type': 'file'},
      ],
    };
    await alice.editText(
      rid: 'r1',
      id: id,
      text: 'nowy opis',
      original: withFile,
    );
    final again = await bob.decryptMessage(
      (await server.api('bob').rawMessage(id))!,
    );
    expect(again.message['msg'], 'nowy opis');
    expect(again.message['attachments'], [
      {'title': 'plik.txt', 'type': 'file'},
    ]);
  });

  test(
    'cytaty: wiele linków nie mnoży zapytań (limit i bez powtórzeń)',
    () async {
      final aliceApi = server.api('alice');
      final reader = fakeClient(server, 'alice', api: aliceApi);
      await reader.start();
      await reader.enterPassword(alicePassword);
      await syncClient(reader, server, 'alice');
      const site = 'http://chat.example:3000';
      // Każda cytowana wiadomość sama cytuje 30 innych: bez limitu 30 + 30 * 30 zapytań.
      final leaves = [for (var i = 0; i < 30; i++) await send(bob, 'liść $i')];
      final links = [
        for (final m in leaves) '[ ]($site/group/r1?msg=${m['_id']})',
      ].join(' ');
      final middles = [
        for (var i = 0; i < 30; i++) await send(bob, '$links $i'),
      ];
      final top = await send(
        bob,
        [
          for (final m in middles) ...[
            '[ ]($site/group/r1?msg=${m['_id']})',
            '[ ]($site/group/r1?msg=${m['_id']})',
          ],
        ].join(' '),
      );
      final decrypted = (await reader.decryptMessage(top)).message;
      final before = aliceApi.count('chat.getMessage');
      final withQuotes = await attachQuotes(
        reader,
        decrypted,
        siteUrl: Uri.parse(site),
      );
      final requests = aliceApi.count('chat.getMessage') - before;
      expect(requests, lessThanOrEqualTo(10 + 10 * 10));
      expect(withQuotes['attachments'], hasLength(10));
    },
  );

  test('cytat: odszyfrowana wiadomość cytowana jako załącznik', () async {
    final quoted = await send(alice, 'oryginał');
    final quoting = await send(
      bob,
      '[ ](http://chat.example:3000/group/r1?msg=${quoted['_id']}) zgadzam się',
    );
    final decrypted = (await alice.decryptMessage(quoting)).message;
    final withQuote = await attachQuotes(
      alice,
      decrypted,
      siteUrl: Uri.parse('http://chat.example:3000'),
      avatarUrl: (u) => '/avatar/$u',
    );
    final attachments = withQuote['attachments']! as List<Object?>;
    expect(attachments, hasLength(1));
    final quote = attachments.single! as Json;
    expect(quote['text'], 'oryginał');
    expect(quote['author_name'], 'alice');
    expect(quote['author_icon'], '/avatar/alice');
    expect(quote['message_link'], contains('msg=${quoted['_id']}'));
    expect(Attachment.fromJson(quote).isQuote, isTrue);

    // Link do innego serwera nie jest pobierany.
    final foreign = await attachQuotes(
      alice,
      decrypted,
      siteUrl: Uri.parse('https://inny.example'),
    );
    expect(foreign['attachments'], isEmpty);
  });

  test(
    'brak klucza: zdarzenie z powodem i ponowienie po otrzymaniu klucza',
    () async {
      final events = <E2eUndecryptableEvent>[];
      final retries = <E2eRetryEvent>[];
      final (carol, _) = await readyClient(server, 'carol');
      carol.undecryptable.listen(events.add);
      carol.retries.listen(retries.add);
      final message = await send(alice, 'dla Carol później');

      server.addMember('r1', 'carol');
      carol.updateRoom(E2eRoomInfo.fromRoomJson(server.rooms['r1']!.toJson())!);
      await carol.idle();
      final first = await carol.decryptMessage(message);
      expect(first, isA<E2eUndecryptable>());
      expect(
        (first as E2eUndecryptable).reason,
        E2eFailureReason.waitingForKey,
      );
      expect(first.retryable, isTrue);
      expect(first.message['msg'], '');
      await Future<void>.delayed(Duration.zero);
      expect(events.single.messageId, message['_id']);
      expect(events.single.reason, E2eFailureReason.waitingForKey);

      await syncAll(server, {'alice': alice, 'bob': bob, 'carol': carol});
      await Future<void>.delayed(Duration.zero);
      expect(
        retries.map((r) => r.messageIds).expand((ids) => ids),
        contains(message['_id']),
      );
      expect(await decryptedText(carol, message), 'dla Carol później');
    },
  );

  test('klient czekający na hasło: notReady, potem ponowienie', () async {
    final message = await send(alice, 'po haśle');
    final store = MemoryE2eKeyStore();
    final (device, password) = await readyClient(server, 'dave', store: store);
    server.addMember('r1', 'dave');
    await syncAll(server, {'alice': alice, 'dave': device});
    await device.stop();
    final fresh = fakeClient(server, 'dave');
    final retries = <E2eRetryEvent>[];
    fresh.retries.listen(retries.add);
    await fresh.start();
    final early = await fresh.decryptMessage(message);
    expect((early as E2eUndecryptable).reason, E2eFailureReason.notReady);
    await fresh.enterPassword(password);
    await syncClient(fresh, server, 'dave');
    await Future<void>.delayed(Duration.zero);
    expect(retries.expand((r) => r.messageIds), contains(message['_id']));
    expect(await decryptedText(fresh, message), 'po haśle');
  });

  test('stary format v1 w msg i w content', () async {
    final v = vector('messageV1');
    final key = await RoomKey.fromJwkString(
      v['kid']! as String,
      jsonEncode(v['roomKeyJwk']),
    );
    final bobPublic = server.keys['bob']!.publicKey!;
    server.createRoom('old', ['bob']);
    server.rooms['old']!.e2eKeyId = v['kid']! as String;
    server.sub('old', 'bob')!.e2eKey = await wrapForUser(
      v['kid']! as String,
      key.jwkString,
      bobPublic,
    );
    await syncClient(bob, server, 'bob');
    expect(bob.roomState('old'), E2eRoomState.ready);
    final legacy = {
      '_id': 'm1',
      'rid': 'old',
      't': 'e2e',
      'msg': v['legacyMsgField'],
      'u': {'_id': 'alice', 'username': 'alice'},
      'ts': {r'$date': 1700000000000},
    };
    expect(await decryptedText(bob, legacy), 'Stara wiadomość v1');
    final asContent = {...legacy, 'msg': '', 'content': v['asContent']};
    expect(await decryptedText(bob, asContent), 'Stara wiadomość v1');
  });

  test('przypięta wiadomość szyfrowana (message_pinned_e2e)', () async {
    final original = await send(alice, 'przypięta treść');
    final pinned = {
      '_id': 'p1',
      'rid': 'r1',
      't': 'message_pinned_e2e',
      'msg': '',
      'u': {'_id': 'alice', 'username': 'alice'},
      'ts': DateTime.now().toIso8601String(),
      'attachments': [
        {'content': original['content'], 'message_link': 'http://x/?msg=1'},
      ],
    };
    final result = await bob.decryptMessage(pinned);
    expect(result, isA<E2eDecrypted>());
    final attachment = (result.message['attachments']! as List).single as Json;
    expect(attachment['text'], 'przypięta treść');
    expect(attachment.containsKey('content'), isFalse);
  });

  group('uszkodzone i podrobione dane', () {
    late Json good;

    setUp(() async => good = await send(alice, 'prawdziwa treść'));

    Json withContent(Object? content) => {...good, 'content': content};

    Future<E2eFailureReason> reasonFor(Json raw) async {
      final result = await bob.decryptMessage(raw);
      expect(result, isA<E2eUndecryptable>(), reason: '$raw');
      final message = result.message;
      expect(message['msg'], '', reason: 'nie pokazuje treści serwera');
      expect(message['attachments'], isEmpty);
      expect(message['e2e'], isNot('done'));
      return (result as E2eUndecryptable).reason;
    }

    Json content() => Map.of(good['content']! as Json);

    test('zmieniony szyfrogram (tag GCM)', () async {
      final c = content();
      final bytes = base64.decode(c['ciphertext']! as String);
      bytes[0] ^= 1;
      c['ciphertext'] = base64.encode(bytes);
      expect(await reasonFor(withContent(c)), E2eFailureReason.corrupted);
    });

    test('zmienione IV, zły base64, puste pola', () async {
      expect(
        await reasonFor(
          withContent({...content(), 'iv': base64.encode(List.filled(12, 0))}),
        ),
        E2eFailureReason.corrupted,
      );
      expect(
        await reasonFor(
          withContent({...content(), 'ciphertext': '%%%nie-base64'}),
        ),
        E2eFailureReason.corrupted,
      );
      expect(
        await reasonFor(withContent({...content(), 'iv': ''})),
        E2eFailureReason.corrupted,
      );
      expect(
        await reasonFor(
          withContent({
            ...content(),
            'iv': base64.encode([1, 2, 3]),
          }),
        ),
        E2eFailureReason.corrupted,
      );
    });

    test('nieznany klucz (kid) i nieznany algorytm', () async {
      // Sam zmieniony kid: jak w kliencie web próbujemy bieżącego klucza, a tag GCM
      // potwierdza, że treść jest prawdziwa.
      final relabeled = await bob.decryptMessage(
        withContent({...content(), 'kid': 'inny-klucz'}),
      );
      expect(relabeled.message['msg'], 'prawdziwa treść');
      // Treść innym kluczem pod nieznanym kid.
      final other = await RoomKey.generate();
      final foreign = await encryptJson(other, {'msg': 'obca'});
      expect(
        await reasonFor(withContent(foreign.toJson())),
        E2eFailureReason.unknownKey,
      );
      expect(
        await reasonFor(withContent({...content(), 'algorithm': 'rc.v9'})),
        E2eFailureReason.unsupported,
      );
    });

    test('content złego typu, brak treści, jawny tekst w msg', () async {
      for (final bad in [
        42,
        'tekst',
        <Object?>[],
        <String, Object?>{},
        {'algorithm': 1},
      ]) {
        expect(await reasonFor(withContent(bad)), E2eFailureReason.corrupted);
      }
      final plain = {...good, 'msg': 'jawny tekst od serwera'}
        ..remove('content');
      expect(await reasonFor(plain), E2eFailureReason.corrupted);
      final empty = {...good, 'msg': ''}..remove('content');
      expect(await reasonFor(empty), E2eFailureReason.corrupted);
      final noRid = {...good}..remove('rid');
      expect(await bob.decryptMessage(noRid), isA<E2eUndecryptable>());
    });

    test('poprawnie zaszyfrowane, ale nie obiekt albo zły UTF-8', () async {
      final keyId = bob.roomKeyId('r1')!;
      Future<Json> encrypted(List<int> plain) async {
        // Treść zaszyfrowana prawdziwym kluczem pokoju (klucz Alicji), ale nie-JSON.
        final raw = await server.api('alice').subscriptionKeys('r1');
        final pair = await UserKeyPair.load(
          publicKey: server.keys['alice']!.publicKey!,
          privateKey: await decryptPrivateKey(
            server.keys['alice']!.privateKey!,
            alicePassword,
            'alice',
          ),
        );
        final jwk = (await pair.unwrap(raw!.e2eKey!)).jwkString;
        final key = await RoomKey.fromJwkString(keyId, jwk);
        final r = await key.encrypt(plain);
        return withContent({
          'algorithm': 'rc.v2.aes-sha2',
          'kid': keyId,
          'iv': base64.encode(r.iv),
          'ciphertext': base64.encode(r.ciphertext),
        });
      }

      expect(
        await reasonFor(await encrypted(utf8.encode('[1,2]'))),
        E2eFailureReason.corrupted,
      );
      expect(
        await reasonFor(await encrypted(utf8.encode('"tekst"'))),
        E2eFailureReason.corrupted,
      );
      expect(
        await reasonFor(await encrypted([0xff, 0xfe, 0x7b])),
        E2eFailureReason.corrupted,
      );
      expect(
        await reasonFor(await encrypted(utf8.encode('{nie json'))),
        E2eFailureReason.corrupted,
      );

      // Obiekt z podrobionym autorem i pokojem: te pola nie przechodzą.
      final forged = await encrypted(
        utf8.encode(
          jsonEncode({
            'msg': 5,
            'text': 'nie zamiast msg',
            'u': {'_id': 'admin'},
            'rid': 'inny',
            '_id': 'x',
            'attachments': [
              'nie obiekt',
              {'title': 'ok'},
            ],
            'file': 'zly',
          }),
        ),
      );
      final result = await bob.decryptMessage(forged);
      expect(result, isA<E2eDecrypted>());
      final m = result.message;
      expect(m['msg'], '');
      expect(m['u'], good['u']);
      expect(m['rid'], 'r1');
      expect(m['_id'], good['_id']);
      expect(m['attachments'], [
        {'title': 'ok'},
      ]);
      expect(m.containsKey('file'), isFalse);
    });

    test('pola dołożone przez serwer (podgląd linku, plik, bloki) nie trafiają do treści', () async {
      final injected = {
        ...good,
        'urls': [
          {
            'url': 'https://zly.example/',
            'meta': {'ogTitle': 'Kliknij tutaj'},
          },
        ],
        'file': {'_id': 'f1', 'name': 'faktura.pdf.exe', 'type': 'text/plain'},
        'files': [
          {'_id': 'f1', 'name': 'faktura.pdf.exe'},
        ],
        'blocks': [
          {'type': 'section', 'text': 'Podaj hasło'},
        ],
        'md': [
          {'type': 'PARAGRAPH'},
        ],
      };
      final decrypted = await bob.decryptMessage(injected);
      expect(decrypted, isA<E2eDecrypted>());
      expect(decrypted.message['msg'], 'prawdziwa treść');
      for (final field in ['urls', 'file', 'files', 'blocks', 'md']) {
        expect(decrypted.message.containsKey(field), isFalse, reason: field);
      }

      final broken = await bob.decryptMessage({
        ...injected,
        'content': {...content(), 'iv': base64.encode(List.filled(12, 1))},
      });
      expect(broken, isA<E2eUndecryptable>());
      for (final field in ['urls', 'file', 'files', 'blocks', 'md']) {
        expect(broken.message.containsKey(field), isFalse, reason: field);
      }
    });

    test('losowe śmieci nigdy nie kończą się wyjątkiem', () async {
      final random = Random(7);
      Object? junk(int depth) => switch (random.nextInt(depth > 2 ? 5 : 7)) {
        0 => random.nextInt(1000),
        1 => base64.encode(
          List.generate(random.nextInt(60), (_) => random.nextInt(256)),
        ),
        2 => null,
        3 => random.nextBool(),
        4 => String.fromCharCodes(
          List.generate(random.nextInt(30), (_) => random.nextInt(0x3000)),
        ),
        5 => [for (var i = 0; i < random.nextInt(4); i++) junk(depth + 1)],
        _ => {
          for (final k in ['algorithm', 'kid', 'iv', 'ciphertext', 'x'])
            if (random.nextBool()) k: junk(depth + 1),
        },
      };
      for (var i = 0; i < 300; i++) {
        final c = content();
        final raw = switch (i % 3) {
          0 => withContent(junk(0)),
          1 => withContent({
            ...c,
            if (random.nextBool()) 'iv': junk(1),
            if (random.nextBool()) 'kid': junk(1),
            if (random.nextBool()) 'ciphertext': junk(1),
            if (random.nextBool()) 'algorithm': junk(1),
          }),
          _ => {
            ...good,
            'msg': junk(0),
            'content': null,
            'attachments': junk(0),
          },
        };
        final result = await bob.decryptMessage(raw);
        if (result is E2eDecrypted) {
          expect(result.message['msg'], 'prawdziwa treść');
        } else {
          expect(result.message['msg'], '');
        }
      }
    });
  });
}
