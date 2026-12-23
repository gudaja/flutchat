// Odporność: 20 000 losowo uszkodzonych wiadomości, kluczy pokoi, subskrypcji, pokoi, kluczy
// prywatnych i plików. Nic nie może rzucić wyjątku spoza pakietu, a treść pokazana jako
// odszyfrowana musi być treścią, którą ktoś naprawdę zaszyfrował kluczem pokoju.

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:test/test.dart';

import 'support/clients.dart';
import 'support/fake_server.dart';

const _iterations = 20000;

void main() {
  test(
    '$_iterations losowo uszkodzonych danych: bez wyjątków, bez fałszywej treści',
    () async {
      final server = FakeE2eServer();
      final log = <String>[];
      final (alice, password) = await readyClient(server, 'alice');
      final (bob, _) = await readyClient(server, 'bob', log: log);
      server.createRoom('r1', ['alice', 'bob']);
      await syncAll(server, {'alice': alice, 'bob': bob});
      expect(bob.roomState('r1'), E2eRoomState.ready);

      final plaintexts = <String>{};
      final good = <Json>[];
      for (var i = 0; i < 8; i++) {
        final text = 'wiadomość $i ${'x' * i}';
        plaintexts.add(text);
        good.add((await alice.sendText(id: newRcId(), rid: 'r1', text: text))!);
      }
      final bobKey = server.sub('r1', 'bob')!.e2eKey!;
      final bobPublic = server.keys['bob']!.publicKey!;
      final storedPrivate = server.keys['alice']!.privateKey!;
      final fileKey = await FileKey.generate();
      final fileBytes = Uint8List.fromList(List.generate(300, (i) => i % 251));
      final fileCipher = await fileKey.encryptBytes(fileBytes);
      final fileHash = hex(await sha256(fileBytes));

      final random = Random(2026);
      final junk = _Junk(random);
      var decryptedCount = 0;
      var rsaBudget = 600;
      var pbkdfBudget = 200;

      for (var i = 0; i < _iterations; i++) {
        final kind = i % 10;
        switch (kind) {
          case 0 || 1 || 2 || 3:
            final raw = _mutateMessage(random, junk, good);
            final result = await bob.decryptMessage(raw);
            final msg = result.message['msg'];
            switch (result) {
              case E2eDecrypted() when raw['t'] == 'message_pinned_e2e':
                decryptedCount++;
                final first = (result.message['attachments']! as List).first;
                expect(plaintexts, contains((first as Json)['text']));
                expect(first.containsKey('content'), isFalse);
              case E2eDecrypted():
                decryptedCount++;
                expect(plaintexts, contains(msg), reason: '$raw');
                expect(result.message.containsKey('content'), isFalse);
              case E2eUndecryptable() when raw['t'] == 'message_pinned_e2e':
                final first = (result.message['attachments']! as List).first;
                expect((first as Json)['text'], '');
              case E2eUndecryptable():
                expect(msg, '', reason: '$raw');
                expect(result.message['attachments'], isEmpty);
              case E2eNotEncrypted():
                expect(raw['t'], isNot('e2e'));
            }
          case 4:
            final json = junk.object(
              const [
                '_id',
                't',
                'encrypted',
                'e2eKeyId',
                'usersWaitingForE2EKeys',
              ],
              idPool: const ['f1', 'f2', 'f3'],
            );
            final room = E2eRoomInfo.fromRoomJson(json);
            if (room != null) bob.updateRoom(room);
          case 5:
            final json = junk.object(
              const [
                'rid',
                'E2EKey',
                'E2ESuggestedKey',
                'oldRoomKeys',
                'suggestedOldRoomKeys',
              ],
              idPool: const ['f1', 'f2', 'f3'],
            );
            final sub = E2eSubscriptionKeys.fromSubscriptionJson(json);
            if (sub != null) bob.updateSubscription(sub);
          case 6:
            // Uszkodzony klucz pokoju (sugestia w pokoju testowym, nie w r1).
            if (rsaBudget-- <= 0) break;
            final key = await _mutateKey(random, bobKey, bobPublic);
            bob
              ..updateRoom(
                E2eRoomInfo.fromRoomJson({
                  '_id': 'k1',
                  't': 'p',
                  'encrypted': true,
                  'e2eKeyId': random.nextBool() ? 'k-id' : null,
                })!,
              )
              ..updateSubscription(
                E2eSubscriptionKeys(
                  rid: 'k1',
                  e2eKey: random.nextBool() ? key : null,
                  suggestedKey: random.nextBool() ? key : null,
                  oldRoomKeys: [
                    if (random.nextBool())
                      E2eOldRoomKey(e2eKeyId: junk.word(), e2eKey: key),
                  ],
                ),
              );
          case 7:
            final stored = _mutatePrivateKey(random, junk, storedPrivate);
            if (stored.contains('"iterations"') && pbkdfBudget-- <= 0) break;
            try {
              await decryptPrivateKey(
                stored,
                random.nextBool() ? password : junk.word(),
                'alice',
              );
            } on E2eException {
              // Oczekiwane: zły format albo złe hasło.
            }
          case 8:
            final attachment = {
              'encryption': random.nextInt(4) == 0
                  ? junk.value(0)
                  : {
                      'key': random.nextInt(4) == 0
                          ? junk.value(0)
                          : {
                              ...fileKey.encryption['key']! as Json,
                              if (random.nextBool()) 'k': junk.value(1),
                            },
                      'iv': random.nextInt(3) == 0
                          ? junk.value(1)
                          : fileKey.encryption['iv'],
                    },
              'hashes': random.nextBool()
                  ? {'sha256': fileHash}
                  : {'sha256': junk.value(1)},
            };
            try {
              final secret = await E2eFileSecret.fromJson(attachment);
              final bytes = _mutateBytes(random, fileCipher);
              final plain = await decryptFileBytes(bytes, secret);
              // Bez błędu tylko wtedy, gdy skrót się zgodził (albo go nie było).
              if (secret.sha256 != null) expect(plain, fileBytes);
            } on E2eException {
              // Oczekiwane.
            }
          case _:
            final text = junk.text();
            parseMentions(text);
            final withQuotes = await attachQuotes(bob, {
              'msg': text,
              'rid': 'r1',
              '_id': 'q',
            }, siteUrl: Uri.parse('http://chat.example:3000'));
            expect(withQuotes['msg'], text);
        }
      }
      await bob.idle();
      expect(decryptedCount, greaterThan(0));
      expect(rsaBudget, lessThanOrEqualTo(0));
      expect(pbkdfBudget, lessThan(200));
      expect(log.where((l) => l.contains('importGroupKey')), isNotEmpty);

      // Klient dalej działa w prawdziwym pokoju.
      expect(bob.roomState('r1'), E2eRoomState.ready);
      final after = await alice.sendText(id: newRcId(), rid: 'r1', text: 'po');
      expect(await decryptedText(bob, after!), 'po');
      for (final line in log) {
        expect(line, isNot(contains(password)));
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

Json _mutateMessage(Random random, _Junk junk, List<Json> good) {
  final base = Map<String, Object?>.of(good[random.nextInt(good.length)]);
  final content = Map<String, Object?>.of(base['content']! as Json);
  switch (random.nextInt(9)) {
    case 0:
      // Zamieniona treść z inną wiadomością tego pokoju.
      base['content'] = good[random.nextInt(good.length)]['content'];
    case 1:
      content['ciphertext'] = _flipBase64(random, content['ciphertext']);
      base['content'] = content;
    case 2:
      content['iv'] = _flipBase64(random, content['iv']);
      base['content'] = content;
    case 3:
      final c = content['ciphertext']! as String;
      content['ciphertext'] = c.substring(0, random.nextInt(c.length));
      base['content'] = content;
    case 4:
      content[['algorithm', 'kid', 'iv', 'ciphertext'][random.nextInt(4)]] =
          junk.value(0);
      base['content'] = content;
    case 5:
      base['content'] = junk.value(0);
    case 6:
      base['msg'] = junk.value(0);
      if (random.nextBool()) base.remove('content');
    case 7:
      base[['rid', '_id', 't', 'e2e', 'attachments'][random.nextInt(5)]] = junk
          .value(0);
    case _:
      // Przypięta wiadomość z uszkodzoną treścią.
      return {
        '_id': junk.word(),
        'rid': random.nextBool() ? 'r1' : junk.value(0),
        't': 'message_pinned_e2e',
        'attachments': [
          {
            'content': random.nextBool()
                ? content
                : {
                    ...content,
                    'ciphertext': _flipBase64(random, content['ciphertext']),
                  },
          },
          if (random.nextBool()) junk.value(0),
        ],
      };
  }
  return base;
}

Object? _flipBase64(Random random, Object? value) {
  if (value is! String || value.isEmpty) return value;
  try {
    final bytes = base64.decode(value);
    if (bytes.isEmpty) return value;
    bytes[random.nextInt(bytes.length)] ^= 1 << random.nextInt(8);
    return base64.encode(bytes);
  } on FormatException {
    return value;
  }
}

Future<String> _mutateKey(Random random, String key, String publicKey) async {
  switch (random.nextInt(5)) {
    case 0:
      return key.substring(0, random.nextInt(key.length));
    case 1:
      final prefix = key.substring(0, key.length - 344);
      return prefix +
          (_flipBase64(random, key.substring(key.length - 344))! as String);
    case 2:
      // Poprawnie zaszyfrowane RSA, ale w środku nie JWK.
      final payload = [
        '{"kty":"oct"}',
        '[1,2,3]',
        '{"alg":"A256GCM","kty":"oct","k":"AAAA"}',
        'zupelnie nie JSON',
        '{"alg":"A128CBC","kty":"oct","k":"${encodeBase64Url(List.filled(16, 1))}"}',
      ][random.nextInt(5)];
      return wrapForUser('k-id', payload, publicKey);
    case 3:
      return 'k-id${base64.encode(List.generate(256, (_) => random.nextInt(256)))}';
    case _:
      return key;
  }
}

String _mutatePrivateKey(Random random, _Junk junk, String stored) {
  final json = Map<String, Object?>.of(jsonDecode(stored) as Json);
  switch (random.nextInt(6)) {
    case 0:
      json['iterations'] = [
        0,
        -1,
        1,
        2,
        1e12,
        'x',
        null,
        99.5,
      ][random.nextInt(8)];
      if (json['iterations'] case final num n when n > 1000) {
        json['iterations'] = 1000;
      }
    case 1:
      json['iv'] = _flipBase64(random, json['iv']);
    case 2:
      json['ciphertext'] = _flipBase64(random, json['ciphertext']);
    case 3:
      json['salt'] = junk.value(0);
    case 4:
      return jsonEncode({r'$binary': junk.value(0)});
    case _:
      return junk.text();
  }
  if (json['iterations'] case final num n when n > 1000) {
    json['iterations'] = 1000;
  }
  return jsonEncode(json);
}

List<int> _mutateBytes(Random random, Uint8List bytes) {
  final copy = Uint8List.fromList(bytes);
  switch (random.nextInt(4)) {
    case 0:
      return copy.sublist(0, random.nextInt(copy.length));
    case 1:
      copy[random.nextInt(copy.length)] ^= 1;
      return copy;
    case 2:
      return [...copy, random.nextInt(256)];
    case _:
      return copy;
  }
}

final class _Junk {
  _Junk(this.random);

  final Random random;

  String word() => String.fromCharCodes(
    List.generate(random.nextInt(12), (_) => 0x21 + random.nextInt(0x5d)),
  );

  String text() => String.fromCharCodes(
    List.generate(random.nextInt(200), (_) {
      final r = random.nextInt(10);
      if (r < 6) return 0x20 + random.nextInt(0x5f);
      if (r < 8) return '@#[]()/:?=.'.codeUnitAt(random.nextInt(11));
      return random.nextInt(0xd7ff);
    }),
  );

  Object? value(int depth) => switch (random.nextInt(depth > 2 ? 6 : 8)) {
    0 => random.nextInt(1 << 31) - (1 << 30),
    1 => base64.encode(
      List.generate(random.nextInt(400), (_) => random.nextInt(256)),
    ),
    2 => null,
    3 => random.nextBool(),
    4 => word(),
    5 => random.nextDouble() * 1e9,
    6 => [for (var i = 0; i < random.nextInt(4); i++) value(depth + 1)],
    _ => {
      for (final k in [
        'algorithm',
        'kid',
        'iv',
        'ciphertext',
        'userId',
        'e2eKeyId',
        'E2EKey',
        'ts',
      ])
        if (random.nextBool()) k: value(depth + 1),
    },
  };

  Json object(List<String> keys, {required List<String> idPool}) => {
    for (final k in keys)
      if (random.nextInt(4) != 0)
        k: k == '_id' || k == 'rid'
            ? (random.nextInt(5) == 0
                  ? value(1)
                  : idPool[random.nextInt(idPool.length)])
            : value(0),
  };
}
