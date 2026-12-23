// Wektory z załącznika A w obie strony. Działa na VM i w przeglądarce
// (`dart test -p chrome test/vectors_test.dart`).

import 'dart:convert';
import 'dart:typed_data';

import 'package:rc_core/rc_core.dart';
import 'package:rc_e2ee/rc_e2ee.dart';
import 'package:rc_e2ee/src/codec.dart';
import 'package:rc_e2ee/src/crypto.dart';
import 'package:rc_e2ee/src/messages.dart';
import 'package:test/test.dart';

import 'support/vectors.dart';

void main() {
  group('privateKeyV2', () {
    final v = vector('privateKeyV2');
    final stored = v['stored']! as Json;

    test('PBKDF2 daje derivedKeyHex', () async {
      final key = await pbkdf2Sha256(
        latin1Bytes(v['password']! as String),
        latin1Bytes(stored['salt']! as String),
        stored['iterations']! as int,
      );
      expect(hex(key), v['derivedKeyHex']);
    });

    test('odszyfrowanie hasłem', () async {
      final plain = await decryptPrivateKey(
        jsonEncode(stored),
        v['password']! as String,
        v['userId']! as String,
      );
      expect(plain, v['plaintext']);
    });

    test('szyfrowanie z tym samym IV i solą daje ten sam zapis', () async {
      final again = await encryptPrivateKey(
        v['plaintext']! as String,
        v['password']! as String,
        v['userId']! as String,
        salt: stored['salt']! as String,
        iv: base64.decode(stored['iv']! as String),
      );
      expect(again, stored);
    });

    test('złe hasło to E2eWrongPasswordException', () async {
      await expectLater(
        decryptPrivateKey(jsonEncode(stored), 'zle haslo', 'TestUserId12345'),
        throwsA(isA<E2eWrongPasswordException>()),
      );
    });
  });

  group('privateKeyV1', () {
    final v = vector('privateKeyV1');

    test('PBKDF2 z solą = userId i 1000 iteracji', () async {
      final key = await pbkdf2Sha256(
        latin1Bytes(v['password']! as String),
        latin1Bytes(v['userId']! as String),
        1000,
      );
      expect(hex(key), v['derivedKeyHex']);
    });

    test(r'odczyt formatu $binary (AES-CBC)', () async {
      final plain = await decryptPrivateKey(
        jsonEncode(v['stored']),
        v['password']! as String,
        v['userId']! as String,
      );
      expect(plain, v['plaintext']);
    });

    test('złe hasło v1 to E2eWrongPasswordException, nie śmieci', () async {
      await expectLater(
        decryptPrivateKey(jsonEncode(v['stored']), 'inne', 'TestUserId12345'),
        throwsA(isA<E2eWrongPasswordException>()),
      );
    });
  });

  group('messageV2', () {
    final v = vector('messageV2');
    final content = E2eEncryptedContent.fromJson(v['content'])!;

    test('JWK klucza pokoju w tej samej postaci co w przeglądarce', () {
      final jwk = v['roomKeyJwk']! as Json;
      final raw = decodeBase64Url(jwk['k']! as String);
      expect(jsonEncode(octJwk('A256GCM', raw)), v['roomKeyJwkString']);
    });

    test('szyfrowanie z podanym IV daje identyczny szyfrogram', () async {
      final key = await RoomKey.fromJwkString(
        v['kid']! as String,
        v['roomKeyJwkString']! as String,
      );
      final encrypted = await encryptJson(
        key,
        jsonDecode(v['plaintextJson']! as String) as Json,
        iv: base64.decode(content.iv!),
      );
      expect(encrypted, content);
      expect(encrypted.toJson(), v['content']);
    });

    test('odszyfrowanie', () async {
      final key = await RoomKey.fromJwkString(
        v['kid']! as String,
        v['roomKeyJwkString']! as String,
      );
      final decoded = decodeContent(content);
      expect(decoded.kid, v['kid']);
      final json = await decryptJson(key, decoded);
      expect(jsonEncode(json), v['plaintextJson']);
    });
  });

  group('messageV1', () {
    final v = vector('messageV1');

    Future<RoomKey> key() =>
        RoomKey.fromJwkString(v['kid']! as String, jsonEncode(v['roomKeyJwk']));

    test('stary format w msg: kid z 12 znaków i AES-128-CBC', () async {
      final decoded = decodeLegacyContent(v['legacyMsgField']! as String);
      expect(decoded.kid, v['kid']);
      expect(decoded.iv, hasLength(16));
      final json = await decryptJson(await key(), decoded);
      expect(jsonEncode(json), v['plaintextJson']);
      expect(sanitizeDecrypted(json)['msg'], 'Stara wiadomość v1');
    });

    test('ten sam szyfrogram jako content rc.v1.aes-sha2', () async {
      final content = E2eEncryptedContent.fromJson(v['asContent'])!;
      final json = await decryptJson(await key(), decodeContent(content));
      expect(json['text'], 'Stara wiadomość v1');
    });
  });

  group('fileCtr', () {
    final v = vector('fileCtr');
    final jwk = v['keyJwk']! as Json;
    final plain = utf8.encode(v['plaintextUtf8']! as String);
    final cipher = base64.decode(v['ciphertextBase64']! as String);

    Future<FileKey> key() => FileKey.fromRaw(
      decodeBase64Url(jwk['k']! as String),
      base64.decode(v['ivBase64']! as String),
    );

    test('szyfrowanie i odszyfrowanie w pamięci', () async {
      final k = await key();
      expect(await k.encryptBytes(plain), cipher);
      expect(await k.decryptBytes(cipher), plain);
    });

    test('strumieniowo, w kawałkach o dziwnych granicach', () async {
      final k = await key();
      Stream<List<int>> chunks(List<int> data) async* {
        for (var i = 0; i < data.length; i += 7) {
          yield data.sublist(i, i + 7 > data.length ? data.length : i + 7);
        }
      }

      final encrypted = await k.encryptStream(chunks(plain)).toList();
      expect(encrypted.expand((c) => c).toList(), cipher);
      final decrypted = await k.decryptStream(chunks(cipher)).toList();
      expect(decrypted.expand((c) => c).toList(), plain);
    });

    test('SHA-256 jawnego pliku', () async {
      expect(hex(await sha256(plain)), v['sha256Hex']);
    });

    test('metadane w formacie klienta web i sprawdzenie skrótu', () async {
      final k = await key();
      final secret = await E2eFileSecret.fromJson({
        'encryption': k.encryption,
        'hashes': {'sha256': v['sha256Hex']},
      });
      expect((k.encryption['key']! as Json)['alg'], 'A256CTR');
      expect(k.encryption['key'], jwk);
      expect(await decryptFileBytes(cipher, secret), plain);
      final streamed = await decryptFileStream(
        Stream.value(cipher),
        secret,
      ).toList();
      expect(streamed.expand((c) => c).toList(), plain);
    });

    test('licznik 64-bitowy zawija się jak w WebCrypto', () async {
      // Licznik z prawą połową FF…FF: drugi blok musi użyć prawej połowy 00…00 bez
      // przeniesienia do lewej, czyli tego samego bloku co licznik H‖00…00.
      final raw = decodeBase64Url(jwk['k']! as String);
      final high = List<int>.generate(8, (i) => i + 1);
      final wrapping = await FileKey.fromRaw(raw, [
        ...high,
        ...List.filled(8, 0xff),
      ]);
      final zero = await FileKey.fromRaw(raw, [...high, ...List.filled(8, 0)]);
      final zeros = Uint8List(32);
      final a = await wrapping.encryptBytes(zeros);
      final b = await zero.encryptBytes(zeros);
      expect(a.sublist(16, 32), b.sublist(0, 16));
    });
  });

  group('rsaWrap', () {
    final v = vector('rsaWrap');

    test('odszyfrowanie PrefixedBase64 kluczem prywatnym', () async {
      final keys = await UserKeyPair.load(
        publicKey: jsonEncode(v['publicJwk']),
        privateKey: jsonEncode(v['privateJwk']),
      );
      final unwrapped = await keys.unwrap(v['wrappedRoomKey']! as String);
      expect(unwrapped.prefix, v['expectedKid']);
      expect(unwrapped.jwkString, v['expectedPlaintext']);
    });

    test('nasze opakowanie odczytuje ten sam klucz', () async {
      final keys = await UserKeyPair.load(
        publicKey: jsonEncode(v['publicJwk']),
        privateKey: jsonEncode(v['privateJwk']),
      );
      final wrapped = await wrapForUser(
        'kid-1',
        v['expectedPlaintext']! as String,
        jsonEncode(v['publicJwk']),
      );
      expect(wrapped, hasLength(5 + 344));
      final unwrapped = await keys.unwrap(wrapped);
      expect(unwrapped.prefix, 'kid-1');
      expect(unwrapped.jwkString, v['expectedPlaintext']);
    });

    test('nowa para RSA ma JWK jak z przeglądarki i działa', () async {
      final pair = await UserKeyPair.generate();
      final public = jsonDecode(pair.publicKey) as Json;
      expect(public.keys, ['alg', 'e', 'ext', 'key_ops', 'kty', 'n']);
      expect(public['alg'], 'RSA-OAEP-256');
      expect(public['e'], 'AQAB');
      expect(decodeBase64Url(public['n']! as String), hasLength(256));
      final key = await RoomKey.generate();
      final wrapped = await wrapForUser(
        key.keyId,
        key.jwkString,
        pair.publicKey,
      );
      expect(wrapped, hasLength(36 + 344));
      expect((await pair.unwrap(wrapped)).jwkString, key.jwkString);
      expect(pair.toString(), isNot(contains(pair.privateKeyJwk)));
    });
  });

  test('hasło: 12 słów BIP-39', () {
    final words = generatePassphrase().split(' ');
    expect(words, hasLength(12));
    expect(words.every((w) => RegExp(r'^[a-z]+$').hasMatch(w)), isTrue);
  });

  test('hasło spoza Latin-1 jest odrzucane, Latin-1 przyjmowane', () {
    expect(
      () => checkE2ePassword('zażółć'),
      throwsA(isA<E2eInvalidPasswordException>()),
    );
    expect(
      () => checkE2ePassword(''),
      throwsA(isA<E2eInvalidPasswordException>()),
    );
    checkE2ePassword('café olé');
  });
}
