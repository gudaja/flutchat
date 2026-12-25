import 'dart:convert';
import 'dart:typed_data';

import 'package:flutchat/src/server/tls/certificate_trust.dart';
import 'package:flutchat/src/server/tls/certificate_trust_storage.dart';
import 'package:flutchat/src/server/tls/sha256_bytes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../storage/secure_session_store_test.dart' show FakeSecureStorage;

CertificateDetails details({
  String host = 'chat.firma.pl',
  int port = 443,
  String sha = 'ab',
}) => CertificateDetails(
  host: host,
  port: port,
  subject: '/CN=$host',
  issuer: '/CN=Firma CA',
  notBefore: DateTime(2026),
  notAfter: DateTime(2027),
  sha256: sha * 32,
);

void main() {
  test('SHA-256 bajtów zgodny z wektorami FIPS 180-4', () {
    String hex(List<int> b) =>
        b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    expect(
      hex(sha256Bytes(utf8.encode('abc'))),
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(
      hex(sha256Bytes(const [])),
      'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
    );
    // Dwa bloki (56 bajtów: dopełnienie nie mieści się w pierwszym).
    expect(
      hex(
        sha256Bytes(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
      ),
      '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
    );
  });

  test('klucz host:port i odcisk do pokazania', () {
    expect(hostPortKey('Chat.Firma.PL', 443), 'chat.firma.pl:443');
    expect(hostPortKey('::1', 8443), '[::1]:8443');
    expect(hostOfKey('[::1]:8443'), '::1');
    expect(
      hostPortOf(Uri.parse('wss://chat.firma.pl/websocket')),
      'chat.firma.pl:443',
    );
    expect(hostPortOf(Uri.parse('ws://chat.firma.pl')), 'chat.firma.pl:80');
    expect(
      hostPortOf(Uri.parse('https://chat.firma.pl/sub')),
      'chat.firma.pl:443',
    );
    expect(formatFingerprint('ab01ff'), 'AB:01:FF');
    expect(formatFingerprint('ab01ff02', lines: true), 'AB:01\nFF:02');
  });

  group('CertificateTrust', () {
    test('zgoda tylko dla tego odcisku i tej pary host:port', () async {
      final trust = CertificateTrust();
      await trust.trust(details());

      expect(trust.accepts(details()), isTrue);
      expect(trust.accepts(details(port: 8443)), isFalse);
      expect(trust.accepts(details(host: 'cdn.firma.pl')), isFalse);
      final changed = details(sha: 'cd');
      expect(trust.accepts(changed), isFalse);
      final rejection = trust.lastRejection(host: 'chat.firma.pl')!;
      expect(rejection.details, changed);
      expect(rejection.changed, isTrue);
    });

    test('ostatnie odrzucenie hosta, nie starsze niż podana chwila', () {
      var now = DateTime(2026, 12, 1, 10);
      final trust = CertificateTrust(now: () => now);
      expect(trust.accepts(details()), isFalse);
      now = DateTime(2026, 12, 1, 11);

      expect(trust.lastRejection(host: 'CHAT.firma.pl'), isNotNull);
      expect(trust.lastRejection(host: 'chat.firma.pl', since: now), isNull);
      expect(trust.lastRejection(host: 'inny.pl'), isNull);
    });

    test(
      'zgoda na certyfikat ważny w chwili zgody wygasa razem z nim',
      () async {
        var now = DateTime(2026, 6);
        final trust = CertificateTrust(now: () => now);
        await trust.trust(details());
        expect(trust.accepts(details()), isTrue);

        now = DateTime(2027, 2);
        expect(trust.accepts(details()), isFalse);
        final rejection = trust.lastRejection(host: 'chat.firma.pl')!;
        expect(rejection.expired, isTrue);
        expect(rejection.changed, isFalse);
        expect(rejection.previous!.savedAt, DateTime(2026, 6));

        // Ponowna zgoda na wygasły już certyfikat obowiązuje dalej.
        await trust.trust(details());
        expect(trust.accepts(details()), isTrue);
      },
    );

    test(
      'certyfikat wygasły już przy zgodzie nie pyta przy kolejnym starcie',
      () async {
        final storage = MemoryCertificateTrustStorage();
        final now = DateTime(2027, 6);
        await CertificateTrust(
          storage: storage,
          now: () => now,
        ).trust(details());

        final restarted = CertificateTrust(storage: storage, now: () => now);
        await restarted.ready;
        expect(restarted.accepts(details()), isTrue);
      },
    );

    test('odmowa dotyczy całej pary host:port, zgoda ją znosi', () async {
      final trust = CertificateTrust();
      expect(trust.accepts(details()), isFalse);
      trust.decline('chat.firma.pl:443');
      expect(trust.isDeclined('chat.firma.pl:443'), isTrue);
      expect(trust.isDeclined('chat.firma.pl:8443'), isFalse);
      // Nowy certyfikat tej pary: na liście odrzuconych ostatnio pokazany.
      expect(trust.accepts(details(sha: 'cd')), isFalse);
      expect(trust.declined.single.details, details(sha: 'cd'));

      await trust.trust(details(sha: 'cd'));
      expect(trust.isDeclined('chat.firma.pl:443'), isFalse);
      expect(trust.declined, isEmpty);
    });

    test('odrzucenie trafia do strumienia', () async {
      final trust = CertificateTrust();
      final events = <CertificateRejection>[];
      trust.rejections.listen(events.add);
      trust.accepts(details());
      await Future<void>.delayed(Duration.zero);
      expect(events.single.details, details());
    });
  });

  group('DeviceCertificateTrustStorage', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('zgody i urząd w ustawieniach, certyfikat klienta tylko w magazynie '
        'haseł; po ponownym uruchomieniu wracają', () async {
      final prefs = await SharedPreferences.getInstance();
      final secure = FakeSecureStorage();
      DeviceCertificateTrustStorage storage() => DeviceCertificateTrustStorage(
        prefs,
        secure: secure,
        systemStoreUsable: () async => true,
      );
      final trust = CertificateTrust(storage: storage());
      await trust.trust(details());
      await trust.setAuthority(
        'chat.firma.pl:443',
        const CertificateAuthorityFile(pem: 'PEM', name: 'ca.pem'),
      );
      await trust.setClient(
        'chat.firma.pl:443',
        ClientCertificate(
          pkcs12: Uint8List.fromList([1, 2, 3]),
          password: 'tajne-haslo',
          name: 'ja.p12',
        ),
      );

      // Sekret nie trafia do ustawień ani do opisu obiektu.
      for (final key in prefs.getKeys()) {
        expect('${prefs.get(key)}', isNot(contains('tajne-haslo')));
      }
      expect(
        trust.clientFor('chat.firma.pl:443').toString(),
        isNot(contains('tajne')),
      );
      expect(secure.data.keys, ['flutchat.tls.klient.chat.firma.pl:443']);

      final restarted = CertificateTrust(storage: storage());
      await restarted.ready;
      expect(restarted.accepts(details()), isTrue);
      expect(restarted.authorityFor('chat.firma.pl:443')?.name, 'ca.pem');
      expect(restarted.clientFor('chat.firma.pl:443')?.password, 'tajne-haslo');
      expect(restarted.clientFor('chat.firma.pl:443')?.pkcs12, [1, 2, 3]);

      await restarted.forget('chat.firma.pl:443');
      await restarted.removeClient('chat.firma.pl:443');
      final again = CertificateTrust(storage: storage());
      await again.ready;
      expect(again.pins, isEmpty);
      expect(again.clientFor('chat.firma.pl:443'), isNull);
      expect(secure.data, isEmpty);
    });

    test('bez magazynu haseł certyfikat klienta tylko w pamięci', () async {
      final prefs = await SharedPreferences.getInstance();
      final secure = FakeSecureStorage()..unavailable = true;
      final storage = DeviceCertificateTrustStorage(
        prefs,
        secure: secure,
        systemStoreUsable: () async => false,
      );
      final trust = CertificateTrust(storage: storage);
      await trust.setClient(
        'chat.firma.pl:443',
        ClientCertificate(pkcs12: Uint8List(1), password: 'x', name: 'ja.p12'),
      );
      expect(trust.clientFor('chat.firma.pl:443'), isNotNull);
      expect(trust.clientsPersistent, isFalse);
      expect(secure.calls, 0);
    });

    test('uszkodzony zapis zgód nie blokuje startu', () async {
      SharedPreferences.setMockInitialValues({
        DeviceCertificateTrustStorage.pinsKey: '[{"hostPort":1},"x",',
      });
      final prefs = await SharedPreferences.getInstance();
      final trust = CertificateTrust(
        storage: DeviceCertificateTrustStorage(
          prefs,
          secure: FakeSecureStorage(),
          systemStoreUsable: () async => true,
        ),
      );
      await trust.ready;
      expect(trust.pins, isEmpty);
    });
  });
}
